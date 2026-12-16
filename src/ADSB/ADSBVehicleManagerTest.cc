/****************************************************************************
 *
 * (c) 2026 Aviant As
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#include "ADSBVehicleManagerTest.h"
#include "ADSBVehicleManager.h"
#include "QGCApplication.h"

#include <QFile>
#include <QStandardPaths>

static ADSBVehicle* addTraffic(ADSBVehicleManager* manager, uint32_t icaoAddress, const QString& callsign)
{
    ADSBVehicle::VehicleInfo_t info = {};
    info.icaoAddress    = icaoAddress;
    info.callsign       = callsign;
    info.location       = QGeoCoordinate(59.67507, 10.9932);
    info.availableFlags = ADSBVehicle::CallsignAvailable | ADSBVehicle::LocationAvailable;
    manager->adsbVehicleUpdate(info);

    return manager->adsbVehicles()->value<ADSBVehicle*>(manager->adsbVehicles()->count() - 1);
}

void ADSBVehicleManagerTest::init(void)
{
    UnitTest::init();

    ADSBVehicleManager(qgcApp(), qgcApp()->toolbox()).unhideAllVehicles();
}

void ADSBVehicleManagerTest::_testAlwaysHiddenAfterRestart(void)
{
    ADSBVehicleManager manager(qgcApp(), qgcApp()->toolbox());
    ADSBVehicle* hidden = addTraffic(&manager, 0x51C304, "LN-ABC");
    addTraffic(&manager, 0x51C305, "LN-DEF");
    manager.setAlwaysHidden(0x51C304, true);

    ADSBVehicleManager restarted(qgcApp(), qgcApp()->toolbox());

    QVERIFY(hidden->hidden());
    QVERIFY(addTraffic(&restarted, 0x51C304, "LN-ABC")->hidden());
    QVERIFY(!addTraffic(&restarted, 0x51C305, "LN-DEF")->hidden());
    QCOMPARE(restarted.alwaysHidden(), QVariantMap({{QString::number(0x51C304), "LN-ABC"}}));
}

void ADSBVehicleManagerTest::_testAlwaysHiddenFromSeveralInstances(void)
{
    ADSBVehicleManager alpha(qgcApp(), qgcApp()->toolbox());
    ADSBVehicleManager beta(qgcApp(), qgcApp()->toolbox());

    alpha.setAlwaysHidden(0x51C304, true);
    beta.setAlwaysHidden(0x51C305, true);

    ADSBVehicleManager restarted(qgcApp(), qgcApp()->toolbox());
    QCOMPARE(restarted.alwaysHidden().keys(), QStringList({QString::number(0x51C304), QString::number(0x51C305)}));
}

void ADSBVehicleManagerTest::_testAlwaysHiddenUpdatesRunningInstance(void)
{
    ADSBVehicleManager alpha(qgcApp(), qgcApp()->toolbox());
    ADSBVehicleManager beta(qgcApp(), qgcApp()->toolbox());
    beta.setToolbox(qgcApp()->toolbox());
    ADSBVehicle* alwaysHidden = addTraffic(&beta, 0x51C304, "LN-ABC");
    ADSBVehicle* temporarilyHidden = addTraffic(&beta, 0x51C305, "LN-DEF");
    beta.setHiddenForADSBVehicle(0x51C305, true);

    alpha.setAlwaysHidden(0x51C304, true);
    QTRY_VERIFY(alwaysHidden->hidden());

    alpha.setAlwaysHidden(0x51C304, false);
    QTRY_VERIFY(!alwaysHidden->hidden());
    QVERIFY(temporarilyHidden->hidden());
}

void ADSBVehicleManagerTest::_testUnhideForgetsAlwaysHidden(void)
{
    ADSBVehicleManager manager(qgcApp(), qgcApp()->toolbox());
    ADSBVehicle* unhidden = addTraffic(&manager, 0x51C306, "LN-GHI");
    manager.setAlwaysHidden(0x51C306, true);
    manager.setAlwaysHidden(0x51C307, true);

    manager.setHiddenForADSBVehicle(0x51C306, false);

    QVERIFY(!unhidden->hidden());
    QCOMPARE(manager.alwaysHidden().keys(), QStringList(QString::number(0x51C307)));
}

void ADSBVehicleManagerTest::_testUnhideAllIncludesOtherInstances(void)
{
    ADSBVehicleManager alpha(qgcApp(), qgcApp()->toolbox());
    ADSBVehicleManager beta(qgcApp(), qgcApp()->toolbox());
    alpha.setAlwaysHidden(0x51C305, true);
    beta.setAlwaysHidden(0x51C304, true);

    alpha.unhideAllVehicles();

    ADSBVehicleManager restarted(qgcApp(), qgcApp()->toolbox());
    QVERIFY(alpha.alwaysHidden().isEmpty());
    QVERIFY(restarted.alwaysHidden().isEmpty());
}

void ADSBVehicleManagerTest::_testLargeIcaoAddress(void)
{
    ADSBVehicleManager manager(qgcApp(), qgcApp()->toolbox());
    ADSBVehicle* adsbVehicle = addTraffic(&manager, 0x90000000, "LN-MNO");

    manager.setAlwaysHidden(0x90000000, true);
    QVERIFY(adsbVehicle->hidden());

    manager.setHiddenForADSBVehicle(0x90000000, false);
    QVERIFY(!adsbVehicle->hidden());
}

void ADSBVehicleManagerTest::_testFailedSaveShowsVehicle(void)
{
    const QString alwaysHiddenPath = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/Aviant/" + QCoreApplication::applicationName() + "/AlwaysHidden";
    const QFile::Permissions permissions = QFile::permissions(alwaysHiddenPath);
    ADSBVehicleManager manager(qgcApp(), qgcApp()->toolbox());
    ADSBVehicle* unhidden = addTraffic(&manager, 0x51C304, "LN-ABC");
    ADSBVehicle* neverSaved = addTraffic(&manager, 0x51C305, "LN-DEF");
    manager.setAlwaysHidden(0x51C304, true);

    QFile::setPermissions(alwaysHiddenPath, QFile::ReadOwner | QFile::ExeOwner);
    manager.setHiddenForADSBVehicle(0x51C304, false);
    manager.setAlwaysHidden(0x51C305, true);
    QFile::setPermissions(alwaysHiddenPath, permissions);

    QVERIFY(!unhidden->hidden());
    QVERIFY(!neverSaved->hidden());
}
