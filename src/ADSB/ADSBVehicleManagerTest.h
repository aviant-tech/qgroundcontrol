/****************************************************************************
 *
 * (c) 2026 Aviant As
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#pragma once

#include "UnitTest.h"

class ADSBVehicleManagerTest : public UnitTest
{
    Q_OBJECT

protected slots:
    void init(void) override;

private slots:
    void _testAlwaysHiddenAfterRestart          (void);
    void _testAlwaysHiddenFromSeveralInstances  (void);
    void _testAlwaysHiddenUpdatesRunningInstance(void);
    void _testUnhideForgetsAlwaysHidden         (void);
    void _testUnhideAllIncludesOtherInstances   (void);
    void _testLargeIcaoAddress                  (void);
    void _testFailedSaveShowsVehicle            (void);
};
