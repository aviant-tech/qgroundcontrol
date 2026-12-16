/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#include "ADSBVehicleManager.h"
#include "QGCLoggingCategory.h"
#include "QGCApplication.h"
#include "SettingsManager.h"
#include "ADSBVehicleManagerSettings.h"

#include <QDebug>
#include <QFile>
#include <QStandardPaths>

ADSBVehicleManager::ADSBVehicleManager(QGCApplication* app, QGCToolbox* toolbox)
    : QGCTool(app, toolbox)
    , _alwaysHiddenDir(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/Aviant/" + QCoreApplication::applicationName() + "/AlwaysHidden")
{
    qmlRegisterUncreatableType<ADSBVehicle>("QGroundControl.ADSBVehicle",1, 0, "ADSBVehicle","Reference only");

    _alwaysHiddenDir.mkpath(".");
    _loadAlwaysHidden();
}

void ADSBVehicleManager::setToolbox(QGCToolbox* toolbox)
{
    QGCTool::setToolbox(toolbox);

    connect(&_adsbVehicleCleanupTimer, &QTimer::timeout, this, &ADSBVehicleManager::_cleanupStaleVehicles);
    connect(&_adsbVehicleCleanupTimer, &QTimer::timeout, this, &ADSBVehicleManager::_loadAlwaysHidden);
    _adsbVehicleCleanupTimer.setSingleShot(false);
    _adsbVehicleCleanupTimer.start(1000);

    ADSBVehicleManagerSettings* settings = qgcApp()->toolbox()->settingsManager()->adsbVehicleManagerSettings();
    if (settings->adsbServerConnectEnabled()->rawValue().toBool()) {
        _tcpLink = new ADSBTCPLink(settings->adsbServerHostAddress()->rawValue().toString(), settings->adsbServerPort()->rawValue().toInt(), this);
        connect(_tcpLink, &ADSBTCPLink::adsbVehicleUpdate,  this, &ADSBVehicleManager::adsbVehicleUpdate,   Qt::QueuedConnection);
        connect(_tcpLink, &ADSBTCPLink::error,              this, &ADSBVehicleManager::_tcpError,           Qt::QueuedConnection);
    }
}

void ADSBVehicleManager::_cleanupStaleVehicles()
{
    // Remove all expired ADSB vehicles, and mark old ones
    for (int i=_adsbVehicles.count()-1; i>=0; i--) {
        ADSBVehicle* adsbVehicle = _adsbVehicles.value<ADSBVehicle*>(i);
        if (adsbVehicle->expired()) {
            qCDebug(ADSBVehicleManagerLog) << "Expired" << QStringLiteral("%1").arg(adsbVehicle->icaoAddress(), 0, 16);
            _adsbVehicles.removeAt(i);
            _adsbICAOMap.remove(adsbVehicle->icaoAddress());
            adsbVehicle->deleteLater();
        }
        else {
            if (adsbVehicle->isOldSignal()) {
                adsbVehicle->setIsOldSignal(true);
            } else {
                adsbVehicle->setIsOldSignal(false);
            }
        }
    }
}

void ADSBVehicleManager::_loadAlwaysHidden()
{
    QVariantMap alwaysHidden;
    for (const QString& icaoAddress : _alwaysHiddenDir.entryList(QDir::Files)) {
        QFile file(_alwaysHiddenDir.filePath(icaoAddress));
        if (file.open(QIODevice::ReadOnly)) {
            alwaysHidden[icaoAddress] = QString::fromUtf8(file.readAll());
        }
    }

    if (alwaysHidden == _alwaysHidden) {
        return;
    }

    for (uint32_t icaoAddress : _adsbICAOMap.keys()) {
        const QString key = QString::number(icaoAddress);
        if (alwaysHidden.contains(key) != _alwaysHidden.contains(key)) {
            _adsbICAOMap[icaoAddress]->setHidden(alwaysHidden.contains(key));
        }
    }

    _alwaysHidden = alwaysHidden;
    emit alwaysHiddenChanged();
}

void ADSBVehicleManager::adsbVehicleUpdate(const ADSBVehicle::VehicleInfo_t vehicleInfo)
{
    uint32_t icaoAddress = vehicleInfo.icaoAddress;

    if (_adsbICAOMap.contains(icaoAddress)) {
        _adsbICAOMap[icaoAddress]->update(vehicleInfo);
    } else {
        if (vehicleInfo.availableFlags & ADSBVehicle::LocationAvailable) {
            ADSBVehicle* adsbVehicle = new ADSBVehicle(vehicleInfo, this);
            adsbVehicle->setHidden(_alwaysHidden.contains(QString::number(icaoAddress)));
            _adsbICAOMap[icaoAddress] = adsbVehicle;
            _adsbVehicles.append(adsbVehicle);
        }
    }
}

void ADSBVehicleManager::_tcpError(const QString errorMsg)
{
    qgcApp()->showAppMessage(tr("ADSB Server Error: %1").arg(errorMsg));
}


ADSBTCPLink::ADSBTCPLink(const QString& hostAddress, int port, QObject* parent)
    : QThread       (parent)
    , _hostAddress  (hostAddress)
    , _port         (port)
{
    moveToThread(this);
    start();
}

ADSBTCPLink::~ADSBTCPLink(void)
{
    if (_socket) {
        QObject::disconnect(_socket, &QTcpSocket::readyRead, this, &ADSBTCPLink::_readBytes);
        _socket->disconnectFromHost();
        _socket->deleteLater();
        _socket = nullptr;
    }
    quit();
    wait();
}

void ADSBTCPLink::run(void)
{
    _hardwareConnect();
    exec();
}

void ADSBTCPLink::_hardwareConnect()
{
    _socket = new QTcpSocket();

    QObject::connect(_socket, &QTcpSocket::readyRead, this, &ADSBTCPLink::_readBytes);

    _socket->connectToHost(_hostAddress, static_cast<quint16>(_port));

    // Give the socket a second to connect to the other side otherwise error out
    if (!_socket->waitForConnected(1000)) {
        qCDebug(ADSBVehicleManagerLog) << "ADSB Socket failed to connect";
        emit error(_socket->errorString());
        delete _socket;
        _socket = nullptr;
        return;
    }

    qCDebug(ADSBVehicleManagerLog) << "ADSB Socket connected";
}

void ADSBTCPLink::_readBytes(void)
{
    if (_socket) {
        QByteArray bytes = _socket->readLine();
        _parseLine(QString::fromLocal8Bit(bytes));
    }
}

void ADSBTCPLink::_parseLine(const QString& line)
{
    if (line.startsWith(QStringLiteral("MSG"))) {
        qCDebug(ADSBVehicleManagerLog) << "ADSB SBS-1" << line;

        QStringList values = line.split(QStringLiteral(","));

        if (values[1] == QStringLiteral("3")) {
            bool icaoOk, altOk, latOk, lonOk;

            uint32_t    icaoAddress =   values[4].toUInt(&icaoOk, 16);
            int         modeCAltitude = values[11].toInt(&altOk);
            double      lat =           values[14].toDouble(&latOk);
            double      lon =           values[15].toDouble(&lonOk);
            QString     callsign =      values[10];

            if (!icaoOk || !altOk || !latOk || !lonOk) {
                return;
            }
            if (lat == 0 && lon == 0) {
                return;
            }

            double altitude = modeCAltitude / 3.048;
            QGeoCoordinate location(lat, lon);

            ADSBVehicle::VehicleInfo_t adsbInfo;
            adsbInfo.icaoAddress = icaoAddress;
            adsbInfo.callsign = callsign;
            adsbInfo.location = location;
            adsbInfo.altitude = altitude;
            adsbInfo.availableFlags = ADSBVehicle::CallsignAvailable | ADSBVehicle::LocationAvailable | ADSBVehicle::AltitudeAvailable;
            emit adsbVehicleUpdate(adsbInfo);
        } else if (values[1] == QStringLiteral("4")) {
            bool icaoOk, headingOk;

            uint32_t    icaoAddress =   values[4].toUInt(&icaoOk, 16);
            double      heading =       values[13].toDouble(&headingOk);

            if (!icaoOk || !headingOk) {
                return;
            }

            ADSBVehicle::VehicleInfo_t adsbInfo;
            adsbInfo.icaoAddress = icaoAddress;
            adsbInfo.heading = heading;
            adsbInfo.availableFlags = ADSBVehicle::HeadingAvailable;
            emit adsbVehicleUpdate(adsbInfo);
        } else if (values[1] == QStringLiteral("1")) {
            bool icaoOk;

            uint32_t icaoAddress = values[4].toUInt(&icaoOk, 16);
            if (!icaoOk) {
                return;
            }

            ADSBVehicle::VehicleInfo_t adsbInfo;
            adsbInfo.icaoAddress = icaoAddress;
            adsbInfo.callsign = values[10];
            adsbInfo.availableFlags = ADSBVehicle::CallsignAvailable;
            emit adsbVehicleUpdate(adsbInfo);
        }
    }
}

void ADSBVehicleManager::setHiddenForADSBVehicle(quint32 icaoAddress, bool hidden)
{
    if (!hidden && _alwaysHidden.contains(QString::number(icaoAddress))) {
        setAlwaysHidden(icaoAddress, false);
        return;
    }

    ADSBVehicle* adsbVehicle = _adsbICAOMap.value(icaoAddress);
    if (adsbVehicle) {
        adsbVehicle->setHidden(hidden);
    } else {
        qCDebug(ADSBVehicleManagerLog) << "ADSBVehicleManager: ICAO address not found";
    }
}

void ADSBVehicleManager::unhideAllVehicles() {
    for (int i=_adsbVehicles.count()-1; i>=0; i--) {
        ADSBVehicle* adsbVehicle = _adsbVehicles.value<ADSBVehicle*>(i);
        if (adsbVehicle) {
            adsbVehicle->setHidden(false);
        }
    }

    for (const QString& icaoAddress : _alwaysHiddenDir.entryList(QDir::Files)) {
        _alwaysHiddenDir.remove(icaoAddress);
    }

    _loadAlwaysHidden();

    if (!_alwaysHidden.isEmpty()) {
        qgcApp()->showAppMessage(tr("Some vehicles could not be removed from the permanently hidden list, and may be hidden again later."));
    }
}

void ADSBVehicleManager::setAlwaysHidden(quint32 icaoAddress, bool alwaysHidden)
{
    ADSBVehicle* adsbVehicle = _adsbICAOMap.value(icaoAddress);
    QFile file(_alwaysHiddenDir.filePath(QString::number(icaoAddress)));

    if (alwaysHidden) {
        const QString callsign = adsbVehicle ? adsbVehicle->callsign().trimmed() : QString();
        if (file.open(QIODevice::WriteOnly)) {
            file.write(callsign.toUtf8());
            file.close();
        } else {
            qgcApp()->showAppMessage(tr("Could not hide the vehicle permanently: %1").arg(file.errorString()));
        }
    } else {
        if (!file.remove() && file.exists()) {
            qgcApp()->showAppMessage(tr("Could not remove the vehicle from the permanently hidden list, and it may be hidden again later: %1").arg(file.errorString()));
        }
        if (adsbVehicle) {
            adsbVehicle->setHidden(false);
        }
    }

    _loadAlwaysHidden();
}
