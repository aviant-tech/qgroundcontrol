/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick                      2.11
import QtQuick.Controls             2.4
import QtLocation                   5.3
import QtPositioning                5.3
import QtQuick.Dialogs              1.2

import QGroundControl               1.0
import QGroundControl.Airspace      1.0
import QGroundControl.Controllers   1.0
import QGroundControl.Controls      1.0
import QGroundControl.FlightDisplay 1.0
import QGroundControl.FlightMap     1.0
import QGroundControl.Palette       1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Vehicle       1.0

FlightMap {
    id:                         _root

    enum TrafficLevel {
        Hidden,
        Yellow,
        Red
    }

    allowGCSLocationCenter:     true
    allowVehicleLocationCenter: !_keepVehicleCentered
    planView:                   false
    zoomLevel:                  QGroundControl.flightMapZoom
    center:                     QGroundControl.flightMapPosition

    property Item pipState: _pipState
    QGCPipState {
        id:         _pipState
        pipOverlay: _pipOverlay
        isDark:     _isFullWindowItemDark
    }

    property var    rightPanelWidth
    property var    planMasterController
    property bool   pipMode:                    false   // true: map is shown in a small pip mode
    property var    toolInsets                          // Insets for the center viewport area

    property var    _activeVehicle:             QGroundControl.multiVehicleManager.activeVehicle
    property var    _planMasterController:      planMasterController
    property var    _geoFenceController:        planMasterController.geoFenceController
    property var    _rallyPointController:      planMasterController.rallyPointController
    property var    _activeVehicleCoordinate:   _activeVehicle ? _activeVehicle.coordinate : QtPositioning.coordinate()
    property real   _toolButtonTopMargin:       parent.height - mainWindow.height + (ScreenTools.defaultFontPixelHeight / 2)
    property real   _toolsMargin:               ScreenTools.defaultFontPixelWidth * 0.75
    property bool   _airspaceEnabled:           QGroundControl.airmapSupported ? (QGroundControl.settingsManager.airMapSettings.enableAirMap.rawValue && QGroundControl.airspaceManager.connected): false
    property var    _flyViewSettings:           QGroundControl.settingsManager.flyViewSettings
    property bool   _keepMapCenteredOnVehicle:  _flyViewSettings.keepMapCenteredOnVehicle.rawValue
    property bool   _showProximityRadar:        _flyViewSettings.showProximityRadar.rawValue
    property bool   _showPositionSetpointLine:  _flyViewSettings.showPositionSetpointLine.rawValue
    property var    _aviantSettings:            QGroundControl.settingsManager.aviantSettings
    property bool   _showTrafficIndicators:     _aviantSettings.showTrafficIndicators.rawValue
    property var    _horizontalConflictDistance:            _aviantSettings.horizontalConflictDistance.value
    property var    _verticalConflictDistance:              _aviantSettings.verticalConflictDistance.value
    property var    _ownDroneHorizontalConflictDistance:    _aviantSettings.ownDroneHorizontalConflictDistance.value
    property var    _ownDroneVerticalConflictDistance:      _aviantSettings.ownDroneVerticalConflictDistance.value
    property var    _ownDroneCallsignRegex:                 _makeCallsignRegex(_aviantSettings.ownDroneCallsignRegex.value)

    // Reserved airspace radii come from the plan file metadata, which only the plan view loads
    property var    _planViewController:        globals.planMasterControllerPlanView
    property real   _takeoffNonSegregatedRadius:  _planViewController ? _planViewController.takeoffNonSegregatedRadius : 0
    property real   _deliveryNonSegregatedRadius: _planViewController ? _planViewController.deliveryNonSegregatedRadius : 0

    property var    _visualItems:               _missionController ? _missionController.visualItems : null
    property int    _visualItemCount:           _visualItems ? _visualItems.count : 0
    property var    _launchCoordinate:          _missionController ? _missionController.plannedHomePosition : QtPositioning.coordinate()
    property var    _winchWaypointCoordinate:   _findWinchWaypointCoordinate(_visualItems, _visualItemCount)

    property bool   _disableVehicleTracking:    false
    property bool   _keepVehicleCentered:       pipMode ? true : false
    property bool   _saveZoomLevelSetting:      true

    // Returns a full-match RegExp for `pattern`, or null if empty or invalid
    function _makeCallsignRegex(pattern) {
        try {
            return pattern ? new RegExp("^(?:" + pattern + ")$") : null
        } catch (e) {
            console.warn("Invalid own drone callsign regex:", pattern, e)
            return null
        }
    }

    // Coordinate at which the mission performs its winch action, invalid if the mission has none.
    // MAV_CMD_DO_WINCH has no coordinate of its own, so the preceding coordinate item is used.
    function _findWinchWaypointCoordinate(items, itemCount) {
        for (var i = 0; i < itemCount; i++) {
            if (items.get(i).command === 42600 /* MAV_CMD_DO_WINCH */) {
                for (var j = i - 1; j >= 1; j--) {
                    if (items.get(j).specifiesCoordinate) {
                        return items.get(j).coordinate
                    }
                }
                break
            }
        }
        return QtPositioning.coordinate()
    }

    function updateAirspace(reset) {
        if(_airspaceEnabled) {
            var coordinateNW = _root.toCoordinate(Qt.point(0,0), false /* clipToViewPort */)
            var coordinateSE = _root.toCoordinate(Qt.point(width,height), false /* clipToViewPort */)
            if(coordinateNW.isValid && coordinateSE.isValid) {
                QGroundControl.airspaceManager.setROI(coordinateNW, coordinateSE, false /*planView*/, reset)
            }
        }
    }

    function _adjustMapZoomForPipMode() {
        _saveZoomLevelSetting = false
        if (pipMode) {
            if (QGroundControl.flightMapZoom > 3) {
                zoomLevel = QGroundControl.flightMapZoom - 3
            }
        } else {
            zoomLevel = QGroundControl.flightMapZoom
        }
        _saveZoomLevelSetting = true
    }

    onPipModeChanged: _adjustMapZoomForPipMode()

    onVisibleChanged: {
        if (visible) {
            // Synchronize center position with Plan View
            center = QGroundControl.flightMapPosition
        }
    }

    onZoomLevelChanged: {
        if (_saveZoomLevelSetting) {
            QGroundControl.flightMapZoom = zoomLevel
            updateAirspace(false)
        }
    }
    onCenterChanged: {
        QGroundControl.flightMapPosition = center
        updateAirspace(false)
    }

    on_AirspaceEnabledChanged: {
        updateAirspace(true)
    }

    // We track whether the user has panned or not to correctly handle automatic map positioning
    Connections {
        target: gesture

        function onPanStarted() {       _disableVehicleTracking = true }
        function onFlickStarted() {     _disableVehicleTracking = true }
        function onPanFinished() {      panRecenterTimer.restart() }
        function onFlickFinished() {    panRecenterTimer.restart() }
    }

    function pointInRect(point, rect) {
        return point.x > rect.x &&
                point.x < rect.x + rect.width &&
                point.y > rect.y &&
                point.y < rect.y + rect.height;
    }

    property real _animatedLatitudeStart
    property real _animatedLatitudeStop
    property real _animatedLongitudeStart
    property real _animatedLongitudeStop
    property real animatedLatitude
    property real animatedLongitude

    onAnimatedLatitudeChanged: _root.center = QtPositioning.coordinate(animatedLatitude, animatedLongitude)
    onAnimatedLongitudeChanged: _root.center = QtPositioning.coordinate(animatedLatitude, animatedLongitude)

    NumberAnimation on animatedLatitude { id: animateLat; from: _animatedLatitudeStart; to: _animatedLatitudeStop; duration: 1000 }
    NumberAnimation on animatedLongitude { id: animateLong; from: _animatedLongitudeStart; to: _animatedLongitudeStop; duration: 1000 }

    function animatedMapRecenter(fromCoord, toCoord) {
        _animatedLatitudeStart = fromCoord.latitude
        _animatedLongitudeStart = fromCoord.longitude
        _animatedLatitudeStop = toCoord.latitude
        _animatedLongitudeStop = toCoord.longitude
        animateLat.start()
        animateLong.start()
    }

    function _insetRect() {
        return Qt.rect(toolInsets.leftEdgeCenterInset,
                       toolInsets.topEdgeCenterInset,
                       _root.width - toolInsets.leftEdgeCenterInset - toolInsets.rightEdgeCenterInset,
                       _root.height - toolInsets.topEdgeCenterInset - toolInsets.bottomEdgeCenterInset)
    }

    function recenterNeeded() {
        var vehiclePoint = _root.fromCoordinate(_activeVehicleCoordinate, false /* clipToViewport */)
        var insetRect = _insetRect()
        return !pointInRect(vehiclePoint, insetRect)
    }

    function updateMapToVehiclePosition() {
        if (animateLat.running || animateLong.running) {
            return
        }
        // We let FlightMap handle first vehicle position
        if (!_keepMapCenteredOnVehicle && firstVehiclePositionReceived && _activeVehicleCoordinate.isValid && !_disableVehicleTracking) {
            if (_keepVehicleCentered) {
                _root.center = _activeVehicleCoordinate
            } else {
                if (firstVehiclePositionReceived && recenterNeeded()) {
                    // Move the map such that the vehicle is centered within the inset area
                    var vehiclePoint = _root.fromCoordinate(_activeVehicleCoordinate, false /* clipToViewport */)
                    var insetRect = _insetRect()
                    var centerInsetPoint = Qt.point(insetRect.x + insetRect.width / 2, insetRect.y + insetRect.height / 2)
                    var centerOffset = Qt.point((_root.width / 2) - centerInsetPoint.x, (_root.height / 2) - centerInsetPoint.y)
                    var vehicleOffsetPoint = Qt.point(vehiclePoint.x + centerOffset.x, vehiclePoint.y + centerOffset.y)
                    var vehicleOffsetCoord = _root.toCoordinate(vehicleOffsetPoint, false /* clipToViewport */)
                    animatedMapRecenter(_root.center, vehicleOffsetCoord)
                }
            }
        }
    }

    function generateLabelTextWithDistance(defaultText, coord) {
        if (!coord || !_activeVehicleCoordinate) {
            return defaultText;
        }
        const distance = _activeVehicleCoordinate.distanceTo(coord);
        if (distance !== undefined) {
            return defaultText + " (" + distance.toFixed(1) + "m)";
        }
        return defaultText;
    }

    on_ActiveVehicleCoordinateChanged: {
        if (_keepMapCenteredOnVehicle && _activeVehicleCoordinate.isValid && !_disableVehicleTracking) {
            _root.center = _activeVehicleCoordinate
        }
    }

    Timer {
        id:         panRecenterTimer
        interval:   10000
        running:    false
        onTriggered: {
            _disableVehicleTracking = false
            updateMapToVehiclePosition()
        }
    }

    Timer {
        interval:       500
        running:        true
        repeat:         true
        onTriggered:    updateMapToVehiclePosition()
    }

    QGCMapPalette { id: mapPal; lightColors: isSatelliteMap }

    Connections {
        target:                 _missionController
        ignoreUnknownSignals:   true
        function onNewItemsFromVehicle() {
            var visualItems = _missionController.visualItems
            if (visualItems && visualItems.count !== 1) {
                mapFitFunctions.fitMapViewportToMissionItems()
                firstVehiclePositionReceived = true
            }
        }
    }

    MapFitFunctions {
        id:                         mapFitFunctions // The name for this id cannot be changed without breaking references outside of this code. Beware!
        map:                        _root
        usePlannedHomePosition:     false
        planMasterController:       _planMasterController
    }

    ObstacleDistanceOverlayMap {
        id: obstacleDistance
        showText: !pipMode
    }

    // Add trajectory lines to the map
    MapPolyline {
        id:         trajectoryPolyline
        line.width: 3
        line.color: "#2E7FE0"
        z:          QGroundControl.zOrderTrajectoryLines
        visible:    !pipMode

        Connections {
            target:                 QGroundControl.multiVehicleManager
            function onActiveVehicleChanged(activeVehicle) {
                trajectoryPolyline.path = _activeVehicle ? _activeVehicle.trajectoryPoints.list() : []
            }
        }

        Connections {
            target:                 _activeVehicle ? _activeVehicle.trajectoryPoints : null
            onPointAdded:           trajectoryPolyline.addCoordinate(coordinate)
            onUpdateLastPoint:      trajectoryPolyline.replaceCoordinate(trajectoryPolyline.pathLength() - 1, coordinate)
            onPointsCleared:        trajectoryPolyline.path = []
        }
    }

    // Add the vehicles to the map
    MapItemView {
        model: QGroundControl.multiVehicleManager.vehicles
        delegate: VehicleMapItem {
            vehicle:        object
            coordinate:     object.coordinate
            map:            _root
            size:           pipMode ? ScreenTools.defaultFontPixelHeight : ScreenTools.defaultFontPixelHeight * 3
            z:              QGroundControl.zOrderVehicles
        }
    }
    // Add distance sensor view
    MapItemView{
        model: QGroundControl.multiVehicleManager.vehicles
        delegate: ProximityRadarMapView {
            vehicle:        object
            coordinate:     object.coordinate
            map:            _root
            z:              QGroundControl.zOrderVehicles
            enabled:        _showProximityRadar
        }
    }

    // Add lines to ADSB vehicles to the map
    MapItemView {
        model: QGroundControl.adsbVehicleManager.adsbVehicles
        delegate: MapPolyline {
            property bool _isOwnDrone:  object && _ownDroneCallsignRegex ? _ownDroneCallsignRegex.test(object.callsign.trim()) : false
            property real _horizontal:  _isOwnDrone ? _ownDroneHorizontalConflictDistance : _horizontalConflictDistance
            property real _vertical:    _isOwnDrone ? _ownDroneVerticalConflictDistance : _verticalConflictDistance
            property int  _level:       !visible ? FlyViewMap.TrafficLevel.Hidden
                                        : get_proximity(object, _activeVehicle, _horizontal, _vertical) ? FlyViewMap.TrafficLevel.Red
                                        : FlyViewMap.TrafficLevel.Yellow
            property int  _spokenLevel: FlyViewMap.TrafficLevel.Hidden

            // A hidden line sets _level to Hidden, which also silences the spoken traffic warning
            visible:    _showTrafficIndicators && object
                            ? !object.hidden && !object.informational && get_proximity(object, _activeVehicle, _horizontal*2, _vertical*2)
                            : false
            line.width: _level === FlyViewMap.TrafficLevel.Red ? 4 : 2
            line.color: _level === FlyViewMap.TrafficLevel.Red ? "red" : "yellow"
            z:          QGroundControl.zOrderVehicles+1
            path:       visible ? [ object.coordinate, _activeVehicle.coordinate ] : []

            on_LevelChanged:        _announce()
            Component.onCompleted:  _announce()

            // Speak when the warning level increases
            function _announce() {
                if (_level > _spokenLevel) {
                    QGroundControl.say(_level === FlyViewMap.TrafficLevel.Red ? qsTr("Traffic close") : qsTr("Traffic"))
                }
                _spokenLevel = _level
            }

            function get_proximity(adsbVehicle, mainVehicle, horizontal_radius, vertical_radius) {
                if (!adsbVehicle || !adsbVehicle.coordinate.isValid || !mainVehicle || !mainVehicle.coordinate.isValid) {
                    return false
                }

                var vertical_distance = 0
                if (!isNaN(adsbVehicle.altitude)) {
                    vertical_distance = Math.abs(adsbVehicle.altitude - mainVehicle.coordinate.altitude)
                }
                var horizontal_distance = adsbVehicle.coordinate.distanceTo(mainVehicle.coordinate)
                return vertical_distance <= vertical_radius && horizontal_distance <= horizontal_radius
            }
        }
    }

    // Add the items associated with each vehicles flight plan to the map
    Repeater {
        model: QGroundControl.multiVehicleManager.vehicles

        PlanMapItems {
            map:                    _root
            largeMapView:           !pipMode
            planMasterController:   masterController
            vehicle:                _vehicle

            property var _vehicle: object

            PlanMasterController {
                id: masterController
                Component.onCompleted: startStaticActiveVehicle(object)
            }
        }
    }

    MapItemView {
        model: pipMode ? undefined : _missionController.directionArrows

        delegate: MapLineArrow {
            fromCoord:      object ? object.coordinate1 : undefined
            toCoord:        object ? object.coordinate2 : undefined
            arrowPosition:  2
            z:              QGroundControl.zOrderWaypointLines
        }
    }

    // Allow custom builds to add map items
    CustomMapItems {
        map:            _root
        largeMapView:   !pipMode
    }

    // Traffic conflict radius
    MapCircle {
        color:          "transparent"
        opacity:        1
        border.color:   "red"
        border.width:   4
        radius:         _horizontalConflictDistance
        center:         _activeVehicleCoordinate
        visible:        _showTrafficIndicators
    }

    // Acceptance radius circle around the aircraft
    MapCircle {
        id:             acceptanceRadiusCircle
        color:          "transparent"
        opacity:        1
        border.color:   "white"
        border.width:   1
        radius:         _activeVehicle ? _activeVehicle.acceptanceRadius : 0
        center:         _activeVehicle ? _activeVehicle.coordinate : QtPositioning.coordinate()
        visible:        _aviantSettings.showAcceptanceRadiusCircle.value && _activeVehicle && _activeVehicle.acceptanceRadius > 0
    }

    // Highlight circle around the target waypoint when "set waypoint" confirmation dialog is active
    MapQuickItem {
        id:             setWaypointHighlight
        property var    _guidedController: globals.guidedControllerFlyView
        property bool   _isSetWaypoint:    _guidedController && _guidedController.confirmDialog.visible && _guidedController.confirmDialog.action === _guidedController.actionSetWaypoint
        property var    _targetItem:       _isSetWaypoint ? _missionController.getVisualItemByMissionSequence(_guidedController.confirmDialog.actionData) : null
        property real   _size:             ScreenTools.defaultFontPixelHeight * 2.5

        coordinate:     _targetItem ? _targetItem.coordinate : QtPositioning.coordinate()
        visible:        _targetItem !== null
        anchorPoint.x:  _size / 2
        anchorPoint.y:  _size / 2
        z:              QGroundControl.zOrderMapItems - 1

        sourceItem: Item {
            width:  setWaypointHighlight._size
            height: setWaypointHighlight._size
            enabled: false
            Rectangle {
                anchors.fill:   parent
                radius:         width / 2
                color:          Qt.rgba(0,0,0,0)
                border.color:   "yellow"
                border.width:   1
            }
        }
    }

    // Reserved airspace circle around the launch position of the mission
    MapCircle {
        color:          "transparent"
        opacity:        1
        border.color:   "magenta"
        border.width:   2
        radius:         _takeoffNonSegregatedRadius
        center:         _launchCoordinate
        visible:        _aviantSettings.showReservedAirspaceCircles.value && radius > 0 && _launchCoordinate.isValid
    }

    // Reserved airspace circle around the winch waypoint of the mission
    MapCircle {
        color:          "transparent"
        opacity:        1
        border.color:   "magenta"
        border.width:   2
        radius:         _deliveryNonSegregatedRadius
        center:         _winchWaypointCoordinate
        visible:        _aviantSettings.showReservedAirspaceCircles.value && radius > 0 && _winchWaypointCoordinate.isValid
    }

    // Labels placed just inside the top edge of the reserved airspace circles
    MapQuickItem {
        coordinate:     _launchCoordinate.atDistanceAndAzimuth(_takeoffNonSegregatedRadius, 0)
        visible:        _aviantSettings.showReservedAirspaceCircles.value && _takeoffNonSegregatedRadius > 0 && _launchCoordinate.isValid
        anchorPoint.x:  sourceItem.width / 2
        anchorPoint.y:  0
        z:              QGroundControl.zOrderMapItems
        sourceItem:     QGCMapLabel {
            map:        _root
            color:      "magenta"
            text:       qsTr("Not deconflicted")
        }
    }

    MapQuickItem {
        coordinate:     _winchWaypointCoordinate.atDistanceAndAzimuth(_deliveryNonSegregatedRadius, 0)
        visible:        _aviantSettings.showReservedAirspaceCircles.value && _deliveryNonSegregatedRadius > 0 && _winchWaypointCoordinate.isValid
        anchorPoint.x:  sourceItem.width / 2
        anchorPoint.y:  0
        z:              QGroundControl.zOrderMapItems
        sourceItem:     QGCMapLabel {
            map:        _root
            color:      "magenta"
            text:       qsTr("Not deconflicted")
        }
    }

    // Flight paths of other scheduled flights, solid when inside their flight window, dashed when it starts soon
    ScheduledFlightsManager {
        id: scheduledFlightsManager
    }

    MapItemView {
        model:      !pipMode && _aviantSettings.showScheduledFlights.value ? scheduledFlightsManager.paths : []
        delegate:   MapPolyline {
            path:       modelData
            line.width: 3
            line.color: "cyan"
            z:          QGroundControl.zOrderWaypointLines - 1
        }
    }

    GeoFenceMapVisuals {
        map:                    _root
        myGeoFenceController:   _geoFenceController
        interactive:            false
        planView:               false
        homePosition:           _activeVehicle && _activeVehicle.homePosition.isValid ? _activeVehicle.homePosition :  QtPositioning.coordinate()
    }

    MapPolyline {
        id:             positionSetpointLine
        visible:        _showPositionSetpointLine && _activeVehicle && _activeVehicle.positionSetpoint.isValid
        path:           _activeVehicle && _activeVehicle.positionSetpoint.isValid ? [_activeVehicle.coordinate, _activeVehicle.positionSetpoint ] : []
        z:              QGroundControl.zOrderMapItems + 1
        line.color:     "white"
        line.width:     1
    }

    // Rally points on map
    MapItemView {
        model: _rallyPointController.points

        delegate: MapQuickItem {
            id:             itemIndicator
            anchorPoint.x:  sourceItem.anchorPointX
            anchorPoint.y:  sourceItem.anchorPointY
            coordinate:     object.coordinate
            z:              QGroundControl.zOrderWaypointLines - 1

            sourceItem: MissionItemIndexLabel {
                id:             itemIndexLabel
                label:          qsTr("R", "rally point map item label")
                hoverHighlight: true
                color:          "grey"
            }
        }
    }

    // Camera trigger points
    MapItemView {
        model: _activeVehicle ? _activeVehicle.cameraTriggerPoints : 0

        delegate: CameraTriggerIndicator {
            coordinate:     object.coordinate
            z:              QGroundControl.zOrderTopMost
        }
    }

    // GoTo Location visuals
    MapQuickItem {
        id:             gotoLocationItem
        visible:        false
        z:              QGroundControl.zOrderMapItems
        anchorPoint.x:  sourceItem.anchorPointX
        anchorPoint.y:  sourceItem.anchorPointY
        sourceItem: MissionItemIndexLabel {
            property string defaultText: gotoLocationItem.inGotoFlightMode ? qsTr("Going here", "Going to location waypoint") : qsTr("Go here", "Go to location waypoint");
            checked:                     true
            index:                       -1
            label:                       _root.generateLabelTextWithDistance(defaultText, gotoLocationItem.coordinate);

            MouseArea {
                id: goToDragArea
                anchors.fill: parent
                preventStealing: true  // Prevent parent items from stealing mouse events, resulting in dragging the map when dragging the gotoLocationItem
                property point lastMousePosition
                
                function shouldBeDraggable() {
                    return globals.guidedControllerFlyView.confirmDialog.visible && globals.guidedControllerFlyView.confirmDialog.action === globals.guidedControllerFlyView.actionGoto
                }

                cursorShape: shouldBeDraggable() ?  Qt.PointingHandCursor : Qt.ArrowCursor
                enabled: shouldBeDraggable()

                onPressed: {
                    lastMousePosition = Qt.point(mouse.x, mouse.y)
                }

                onPositionChanged: {
                    if (pressed) {
                        const newCenter = mapToItem(_root, mouse.x, mouse.y)
                        gotoLocationItem.coordinate = _root.toCoordinate(newCenter)
                    }
                }

                onReleased: {
                    const newCenter = mapToItem(_root, mouse.x, mouse.y)
                    if (newCenter && newCenter !== lastMousePosition) {
                        globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionGoto, gotoLocationItem.coordinate, gotoLocationItem)
                        gotoLocationItem.show(gotoLocationItem.coordinate) // Show the goto indicator again as it gets hidden by confirmAction()
                    }
                }
            }
        }

        property bool inGotoFlightMode: _activeVehicle ? _activeVehicle.flightMode === _activeVehicle.gotoFlightMode : false

        onInGotoFlightModeChanged: {
            if (!inGotoFlightMode && gotoLocationItem.visible) {
                // Hide goto indicator when vehicle falls out of guided mode
                gotoLocationItem.visible = false
            }
        }

        Connections {
            target: QGroundControl.multiVehicleManager
            function onActiveVehicleChanged(activeVehicle) {
                if (!activeVehicle) {
                    gotoLocationItem.visible = false
                }
            }
        }

        function show(coord) {
            gotoLocationItem.coordinate = coord
            gotoLocationItem.visible = true
        }

        function hide() {
            gotoLocationItem.visible = false
        }

        function actionConfirmed() {
            // We leave the indicator visible. The handling for onInGuidedModeChanged will hide it.
        }

        function actionCancelled() {
            hide()
        }
    }

    // Orbit editing visuals
    QGCMapCircleVisuals {
        id:             orbitMapCircle
        mapControl:     parent
        mapCircle:      _mapCircle
        visible:        false

        property alias center:              _mapCircle.center
        property alias clockwiseRotation:   _mapCircle.clockwiseRotation
        readonly property real defaultRadius: 30

        Connections {
            target: QGroundControl.multiVehicleManager
            function onActiveVehicleChanged(activeVehicle) {
                if (!activeVehicle) {
                    orbitMapCircle.visible = false
                }
            }
        }

        function show(coord) {
            _mapCircle.radius.rawValue = defaultRadius
            orbitMapCircle.center = coord
            orbitMapCircle.visible = true
        }

        function hide() {
            orbitMapCircle.visible = false
        }

        function actionConfirmed() {
            // Live orbit status is handled by telemetry so we hide here and telemetry will show again.
            hide()
        }

        function actionCancelled() {
            hide()
        }

        function radius() {
            return _mapCircle.radius.rawValue
        }

        Component.onCompleted: globals.guidedControllerFlyView.orbitMapCircle = orbitMapCircle

        QGCMapCircle {
            id:                 _mapCircle
            interactive:        true
            radius.rawValue:    30
            showRotation:       true
            clockwiseRotation:  true
        }
    }

    // ROI Location visuals
    MapQuickItem {
        id:             roiLocationItem
        visible:        _activeVehicle && _activeVehicle.isROIEnabled
        z:              QGroundControl.zOrderMapItems
        anchorPoint.x:  sourceItem.anchorPointX
        anchorPoint.y:  sourceItem.anchorPointY
        sourceItem: MissionItemIndexLabel {
            checked:    true
            index:      -1
            label:      qsTr("ROI here", "Make this a Region Of Interest")
        }

        //-- Visibilty controlled by actual state
        function show(coord) {
            roiLocationItem.coordinate = coord
        }

        function hide() {
        }

        function actionConfirmed() {
        }

        function actionCancelled() {
        }
    }

    // Orbit telemetry visuals
    QGCMapCircleVisuals {
        id:             orbitTelemetryCircle
        mapControl:     parent
        mapCircle:      _activeVehicle ? _activeVehicle.orbitMapCircle : null
        visible:        _activeVehicle ? _activeVehicle.orbitActive : false
    }

    MapQuickItem {
        id:             orbitCenterIndicator
        anchorPoint.x:  sourceItem.anchorPointX
        anchorPoint.y:  sourceItem.anchorPointY
        coordinate:     _activeVehicle ? _activeVehicle.orbitMapCircle.center : QtPositioning.coordinate()
        visible:        orbitTelemetryCircle.visible

        sourceItem: MissionItemIndexLabel {
            checked:    true
            index:      -1
            label:      qsTr("Orbit", "Orbit waypoint")
        }
    }

    // Handle guided mode clicks
    MouseArea {
        anchors.fill: parent

        QGCMenu {
            id: clickMenu
            property var coord
            QGCMenuItem {
                property string defaultText: qsTr("Go to location");
                text:                        _root.generateLabelTextWithDistance(defaultText, clickMenu.coord);
                visible:                     globals.guidedControllerFlyView.showGotoLocation

                onTriggered: {
                    globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionGoto, clickMenu.coord, gotoLocationItem)
                    gotoLocationItem.show(clickMenu.coord)
                }
            }
            QGCMenuItem {
                text:           qsTr("Orbit at location")
                visible:        globals.guidedControllerFlyView.showOrbit

                onTriggered: {
                    orbitMapCircle.show(clickMenu.coord)
                    globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionOrbit, clickMenu.coord, orbitMapCircle)
                }
            }
            QGCMenuItem {
                text:           qsTr("ROI at location")
                visible:        globals.guidedControllerFlyView.showROI

                onTriggered: {
                    roiLocationItem.show(clickMenu.coord)
                    globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionROI, clickMenu.coord, roiLocationItem)
                }
            }
        }

        onClicked: {
            if (globals.guidedControllerFlyView.showGotoLocation || globals.guidedControllerFlyView.showOrbit || globals.guidedControllerFlyView.showROI) {
                orbitMapCircle.hide()
                gotoLocationItem.hide()
                var clickCoord = _root.toCoordinate(Qt.point(mouse.x, mouse.y), false /* clipToViewPort */)
                clickMenu.coord = clickCoord
                clickMenu.popup()
            }
        }
    }

    // Add ADSB vehicles to the map
    MapItemView {
        model: QGroundControl.adsbVehicleManager.adsbVehicles
        delegate: VehicleMapItem {
            coordinate:     object ? object.coordinate : QtPositioning.coordinate(0, 0)
            altitude:       object ? object.altitude : 0
            callsign:       object ? object.callsign : ""
            heading:        object ? object.heading : 0
            alert:          object ? object.alert : false
            emitterType:    object ? object.emitterType : 0
            icaoAddress:    object ? object.icaoAddress : ""
            map:            _root
            z:              QGroundControl.zOrderVehicles
            visible:        object ? !object.hidden : false
            oldSignal:      object ? object.oldSignal : false
            informational:  object ? object.informational : false
        }
    }

    // Airspace overlap support
    MapItemView {
        model:              _airspaceEnabled && QGroundControl.settingsManager.airMapSettings.enableAirspace && QGroundControl.airspaceManager.airspaceVisible ? QGroundControl.airspaceManager.airspaces.circles : []
        delegate: MapCircle {
            center:         object.center
            radius:         object.radius
            color:          object.color
            border.color:   object.lineColor
            border.width:   object.lineWidth
        }
    }

    MapItemView {
        model:              _airspaceEnabled && QGroundControl.settingsManager.airMapSettings.enableAirspace && QGroundControl.airspaceManager.airspaceVisible ? QGroundControl.airspaceManager.airspaces.polygons : []
        delegate: MapPolygon {
            path:           object.polygon
            color:          object.color
            border.color:   object.lineColor
            border.width:   object.lineWidth
        }
    }

    MapScale {
        id:                 mapScale
        anchors.margins:    _toolsMargin
        anchors.left:       parent.left
        anchors.top:        parent.top
        mapControl:         _root
        buttonsOnLeft:      false
        visible:            !ScreenTools.isTinyScreen && QGroundControl.corePlugin.options.flyView.showMapScale && mapControl.pipState.state === mapControl.pipState.windowState

        property real centerInset: visible ? parent.height - y : 0
    }

}
