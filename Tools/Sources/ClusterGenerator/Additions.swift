extension Generator {
    /// What the SDK's file leaves out, in its language. Here in our own words, from the specification and from matter.js
    /// (Apache License 2.0). Once the SDK has one of them, the generator stops: remove it from here.
    static let additions = """
        // Mode Base (application cluster specification, section 1.10). From 64, a kind of cluster has its own: those of the
        // robot vacuums are the only ones.
        enum ModeChangeStatus : enum8 {
          kSuccess = 0;
          kUnsupportedMode = 1;
          kGenericFailure = 2;
          kInvalidInMode = 3;
          kCleaningInProgress = 64;
          kStuck = 65;
          kDustBinMissing = 66;
          kDustBinFull = 67;
          kWaterTankEmpty = 68;
          kWaterTankMissing = 69;
          kWaterTankLidOpen = 70;
          kMopCleaningPadMissing = 71;
          kBatteryLow = 72;
        }

        // Application cluster specification, section 2.17, new in Matter 1.6.
        provisional cluster TemperatureAlarm = 100 {
          revision 1;

          bitmap AlarmBitmap : bitmap32 {
            kCriticalOverTemperatureAlarm = 0x1;
            kMajorOverTemperatureAlarm = 0x2;
            kMinorOverTemperatureAlarm = 0x4;
            kMinorUnderTemperatureAlarm = 0x8;
            kMajorUnderTemperatureAlarm = 0x10;
            kCriticalUnderTemperatureAlarm = 0x20;
          }

          bitmap Feature : bitmap32 {
            kReset = 0x1;
            kOverTemperature = 0x100000;
            kUnderTemperature = 0x200000;
            kMajorThreshold = 0x400000;
            kMinorThreshold = 0x800000;
            kOverCriticalAdjustable = 0x1000000;
            kOverMajorAdjustable = 0x2000000;
            kOverMinorAdjustable = 0x4000000;
            kUnderMinorAdjustable = 0x8000000;
            kUnderMajorAdjustable = 0x10000000;
            kUnderCriticalAdjustable = 0x20000000;
          }

          info event Notify = 0 {
            AlarmBitmap active = 0;
            AlarmBitmap inactive = 1;
            AlarmBitmap state = 2;
            AlarmBitmap mask = 3;
          }

          readonly attribute AlarmBitmap mask = 0;
          readonly attribute optional AlarmBitmap latch = 1;
          readonly attribute AlarmBitmap state = 2;
          readonly attribute AlarmBitmap supported = 3;
          readonly attribute optional temperature criticalOverTemperatureThreshold = 128;
          readonly attribute optional temperature majorOverTemperatureThreshold = 129;
          readonly attribute optional temperature minorOverTemperatureThreshold = 130;
          readonly attribute optional temperature minorUnderTemperatureThreshold = 131;
          readonly attribute optional temperature majorUnderTemperatureThreshold = 132;
          readonly attribute optional temperature criticalUnderTemperatureThreshold = 133;

          request struct ResetRequest {
            AlarmBitmap alarms = 0;
          }

          request struct ModifyEnabledAlarmsRequest {
            AlarmBitmap mask = 0;
          }

          request struct SetTemperatureAlarmThresholdsRequest {
            optional temperature criticalOverTemperatureThreshold = 0;
            optional temperature majorOverTemperatureThreshold = 1;
            optional temperature minorOverTemperatureThreshold = 2;
            optional temperature minorUnderTemperatureThreshold = 3;
            optional temperature majorUnderTemperatureThreshold = 4;
            optional temperature criticalUnderTemperatureThreshold = 5;
          }

          command Reset(ResetRequest): DefaultSuccess = 0;
          command ModifyEnabledAlarms(ModifyEnabledAlarmsRequest): DefaultSuccess = 1;
          command SetTemperatureAlarmThresholds(SetTemperatureAlarmThresholdsRequest): DefaultSuccess = 128;
        }
        """
}
