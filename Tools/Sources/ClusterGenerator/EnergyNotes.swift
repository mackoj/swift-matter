extension Generator {
    /// What makes, uses, stores, measures and sells energy.
    static let energy = [
        electricalPowerMeasurement, electricalEnergyMeasurement, energyEvse, waterHeaterManagement,
        deviceEnergyManagement, energyPreference, powerTopology, electricalGridConditions, commodityPrice,
        commodityTariff, commodityMetering, meterIdentification,
    ]

    private static let provisional = " Provisional in Matter 1.6.1 itself, so it can still change."
    private static let newer = " Others may come from a newer device."

    // MARK: Measures

    private static let electricalPowerMeasurement = ClusterNotes(
        source: "ElectricalPowerMeasurement",
        doc:
            "Electrical Power Measurement (application cluster specification, section 2.13): the electricity that goes "
            + "through a device now. What comes in is positive, and what goes out negative.",
        features: [
            "kDirectCurrent": "It measures direct current.", "kAlternatingCurrent": "It measures alternating current.",
            "kPolyphasePower": "It measures all the phases together.",
            "kHarmonics": "It measures the harmonics of the current.",
            "kPowerQuality": "It measures the phases of the harmonics.",
        ],
        attributes: [
            "powerMode": "Direct or alternating.",
            "numberOfMeasurementTypes": "How many kinds of measures it can take.",
            "accuracy": "What it can measure, and how precisely.",
            "ranges": "The lowest and the highest of each measure during the last period.",
            "voltage": "`nil` when it can't be measured, as for the other measures.",
            "activePower": "The power that does some work: what a bill counts.",
            "apparentCurrent": "The square root of the sum of the squares of the active and reactive currents.",
            "frequency": .init(type: "Frequency"),
            "harmonicCurrents": "In milliamperes.",
            "harmonicPhases": "In thousandths of a degree: positive when it leads.",
            "powerFactor": "In hundredths of a percent, from -10 000 to 10 000.",
            "neutralCurrent": "What the phases don't balance.",
        ],
        types: [
            "PowerModeEnum": .init(doc: "Direct or alternating." + newer),
            "MeasurementTypeEnum": .init(
                doc:
                    "What is measured, and the unit of the numbers next to it, in thousandths: millivolts, milliamperes, "
                    + "milliwatts, millihertz or milliwatt-hours." + newer,
                values: ["kPowerFactor": "In hundredths of a percent."]),
            "MeasurementAccuracyStruct": .init(
                doc: "What a meter can measure, and how precisely. ``measurementType`` gives the unit.",
                fields: ["measured": .init(doc: "Whether it is measured, and not worked out.", name: "isMeasured")]),
            "MeasurementAccuracyRangeStruct": .init(
                doc: "How precise a meter is between two values.",
                fields: [
                    "percentMax": .init(doc: "The largest error, as a part of the value."),
                    "fixedMax": .init(doc: "The largest error, in the unit of the value."),
                ]),
            "HarmonicMeasurementStruct": .init(
                doc: "A harmonic of a current.",
                fields: [
                    "order": .init(doc: "3 for three times the frequency."),
                    "measurement": .init(
                        doc:
                            "In milliamperes in ``harmonicCurrents``, in thousandths of a degree in ``harmonicPhases``."
                    ),
                ]),
            "MeasurementRangeStruct": .init(
                doc:
                    "The lowest and the highest of a measure during a period. A device that doesn't know the date counts "
                    + "from when it started.",
                fields: [
                    "min": .init(doc: "In the unit of ``measurementType``."),
                    "max": .init(doc: "In the unit of ``measurementType``."),
                    "minTimestamp": .init(doc: "When ``min`` was measured."),
                    "maxTimestamp": .init(doc: "When ``max`` was measured."),
                    "startSystime": .init(doc: "In milliseconds since the device started."),
                    "endSystime": .init(doc: "In milliseconds since the device started."),
                    "minSystime": .init(doc: "In milliseconds since the device started."),
                    "maxSystime": .init(doc: "In milliseconds since the device started."),
                ]),
        ],
        events: ["MeasurementPeriodRanges": "A period ended."])

    private static let electricalEnergyMeasurement = ClusterNotes(
        source: "ElectricalEnergyMeasurement",
        doc: "Electrical Energy Measurement (application cluster specification, section 2.12): the energy that went "
            + "through a device, in and out.",
        features: [
            "kImportedEnergy": "It measures what comes in.", "kExportedEnergy": "It measures what goes out.",
            "kCumulativeEnergy": "It measures since it was made.",
            "kPeriodicEnergy": "It measures during each of its periods.",
        ],
        attributes: [
            "accuracy": .init("How precisely it measures.", type: "ElectricalPowerMeasurement.MeasurementAccuracy"),
            "cumulativeEnergyImported": "What came in since the last reset. `nil` when it can't be measured.",
            "cumulativeEnergyExported": "What went out since the last reset. `nil` when it can't be measured.",
            "periodicEnergyImported": "What came in during the last period. `nil` when it can't be measured.",
            "periodicEnergyExported": "What went out during the last period. `nil` when it can't be measured.",
            "cumulativeEnergyReset": "When the energies were last zero.",
        ],
        types: [
            "EnergyMeasurementStruct": .init(
                doc:
                    "An energy, and when it was measured. A device that doesn't know the date counts from when it started.",
                fields: [
                    "startTimestamp": .init(doc: "`nil` for an energy since the last reset."),
                    "startSystime": .init(doc: "In milliseconds since the device started."),
                    "endSystime": .init(doc: "In milliseconds since the device started."),
                ]),
            "CumulativeEnergyResetStruct": .init(
                doc: "When the energies were last zero.",
                fields: [
                    "importedResetSystime": .init(doc: "In milliseconds since the device started."),
                    "exportedResetSystime": .init(doc: "In milliseconds since the device started."),
                ]),
        ],
        events: [
            "CumulativeEnergyMeasured": "The energies since the last reset, now.",
            "PeriodicEnergyMeasured": "A period ended.",
        ])

    // MARK: Appliances

    private static let energyEvse = ClusterNotes(
        source: "EnergyEvse",
        doc:
            "Energy EVSE (application cluster specification, section 9.3): a charging station for an electric vehicle.",
        features: [
            "kChargingPreferences": "It takes targets, such as 80 % at 7 in the morning.",
            "kSoCReporting": .init("The vehicle tells how full its battery is.", name: "stateOfChargeReporting"),
            "kPlugAndCharge": "The vehicle says who it is.", "kRFID": "It reads cards.",
            "kV2X": .init("It can take energy from the vehicle.", name: "v2x"),
        ],
        attributes: [
            "state": "What the vehicle does. `nil` when it is unknown.",
            "supplyState": "What the vehicle may do.",
            "faultState": "What is wrong, when ``supplyState`` is `disabledError`.",
            "chargingEnabledUntil": "`nil` for always, and a date in the past for never.",
            "dischargingEnabledUntil": "`nil` for always, and a date in the past for never.",
            "circuitCapacity": "What the circuit of the station can take.",
            "maximumChargeCurrent": "The vehicle can take less.",
            "userMaximumChargeCurrent": "What the user wants at most.",
            "randomizationDelayWindow": "A charge starts at random within this time, so that not all start at once.",
            "nextChargeStartTime": "`nil` when nothing is planned.",
            "nextChargeTargetTime": "`nil` when nothing is planned.",
            "nextChargeRequiredEnergy": "`nil` when nothing is planned, or for a target in percent.",
            "nextChargeTargetSoC": "In percent. `nil` when nothing is planned, or for a target in energy.",
            "approximateEVEfficiency": "In metres for a kilowatt-hour, to tell a range: 4 800 is 4.8 km/kWh.",
            "stateOfCharge": "How full the battery of the vehicle is, in percent.",
            "sessionID": "A session goes from when a vehicle is plugged in to when it is unplugged.",
            "sessionEnergyCharged": "From the station to the vehicle.",
            "sessionEnergyDischarged": "From the vehicle to the station.",
        ],
        types: [
            "StateEnum": .init(
                doc: "What a vehicle does." + newer,
                values: [
                    "kPluggedInNoDemand": "It wants nothing.",
                    "kPluggedInDemand": "It wants to charge, and the station doesn't let it.",
                    "kSessionEnding": "It is being unplugged.", "kFault": "``EnergyEvse/faultState`` says which.",
                ]),
            "SupplyStateEnum": .init(
                doc: "What a vehicle may do." + newer,
                values: [
                    "kDisabledError": "Something is wrong: ``EnergyEvse/faultState``.",
                    "kDisabledDiagnostics": "The station tests itself.", "kEnabled": "Both charge and discharge.",
                ]),
            "FaultStateEnum": .init(
                doc: "What is wrong with a charging station." + newer,
                values: [
                    "kMeterFailure": "It can't measure.",
                    "kContactWetFailure": "There is a voltage when the contactor is open.",
                    "kContactDryFailure": "There is no voltage when the contactor is closed.",
                    "kGroundFault": "The current that comes back isn't the one that went.",
                    "kEmergencyStop": "Someone pressed the button.",
                ]),
            "EnergyTransferStoppedReasonEnum": .init(doc: "Who stopped a charge." + newer),
            "TargetDayOfWeekBitmap": .init(doc: "Days of the week."),
            "ChargingTargetScheduleStruct": .init(
                doc: "The targets of some days of the week.",
                fields: [
                    "dayOfWeekForSequence": .init(doc: "A day can be in one schedule only.", name: "days"),
                    "chargingTargets": .init(doc: "10 at most."),
                ]),
            "ChargingTargetStruct": .init(
                doc: "How much a vehicle should have, and when.",
                fields: [
                    "targetTimeMinutesPastMidnight": .init(doc: "360 is 6 in the morning."),
                    "targetSoC": .init(
                        doc:
                            "How full the battery should be, in percent. A station with ``Features/stateOfChargeReporting`` "
                            + "needs it, and another takes only 100."),
                    "addedEnergy": .init(
                        doc: "How much to add, for a station that can't tell how full the battery is."),
                ]),
            "GetTargetsResponse": .init(doc: "The targets of the user."),
        ],
        fields: [
            "chargingEnabledUntil": .init(doc: "`nil` for always."),
            "dischargingEnabledUntil": .init(doc: "`nil` for always."),
        ],
        commands: [
            "Disable": "Stops the charge and the discharge, and allows neither.",
            "EnableCharging": "Lets the vehicle charge.", "EnableDischarging": "Lets the vehicle give energy.",
            "StartDiagnostics": "Makes the station test itself. It has to be disabled.",
            "SetTargets": .init(
                "Replaces the targets of the days that it gives.",
                fields: ["chargingTargetSchedules": .init(doc: "7 at most, without a day in two of them.")]),
            "GetTargets": "Asks for the targets.", "ClearTargets": "Removes all the targets.",
        ],
        events: [
            "EVConnected": "A vehicle was plugged in.",
            "EVNotDetected": .init(
                "The vehicle was unplugged.", fields: ["state": .init(doc: "What the vehicle did before.")]),
            "EnergyTransferStarted": "A charge or a discharge started.",
            "EnergyTransferStopped": .init(
                "A charge or a discharge stopped.",
                fields: [
                    "state": .init(doc: "What the vehicle did before."),
                    "energyTransferred": .init(doc: "From the station to the vehicle, since the start."),
                    "energyDischarged": .init(doc: "From the vehicle to the station, since the start."),
                ]),
            "Fault": .init(
                "Something went wrong, or is right again.",
                fields: [
                    "faultStatePreviousState": .init(name: "previous"),
                    "faultStateCurrentState": .init(name: "current"),
                ]),
            "RFID": .init("It read a card.", fields: ["uid": .init(doc: "4, 7 or 10 bytes.")]),
        ])

    private static let waterHeaterManagement = ClusterNotes(
        source: "WaterHeaterManagement",
        doc: "Water Heater Management (application cluster specification, section 9.5): a tank of hot water."
            + provisional,
        features: [
            "kEnergyManagement": "It tells how much energy it needs.",
            "kTankPercent": "It tells how much of its water is hot.",
        ],
        attributes: [
            "heaterTypes": "What it can heat with.", "heatDemand": "What heats now. Empty when nothing does.",
            "tankVolume": "In litres.", "estimatedHeatRequired": "What it takes to get to the setpoint.",
            "tankPercentage": "How much of the water is hot.",
        ],
        types: [
            "BoostStateEnum": .init(doc: "Whether a tank heats more than usual." + newer),
            "WaterHeaterHeatSourceBitmap": .init(
                doc: "What heats the water.", name: "HeatSource",
                values: ["kBoiler": "It burns something, such as gas."]),
            "WaterHeaterBoostInfoStruct": .init(
                doc: "How to heat more than usual.", name: "BoostInfo",
                fields: [
                    "oneShot": .init(doc: "Whether it ends as soon as the water is hot."),
                    "emergencyBoost": .init(doc: "Whether to be quick rather than thrifty."),
                    "temporarySetpoint": .init(doc: "Instead of the setpoint of the ``Thermostat``."),
                    "targetPercentage": .init(doc: "How much of the water to heat."),
                    "targetReheat": .init(doc: "How little hot water can be left before it heats again, in percent."),
                ]),
        ],
        commands: [
            "Boost": "Heats more than usual for some time.", "CancelBoost": "Goes back to heating as usual.",
        ],
        events: ["BoostStarted": "It heats more than usual.", "BoostEnded": "It heats as usual again."])

    private static let deviceEnergyManagement = ClusterNotes(
        source: "DeviceEnergyManagement",
        doc: "Device Energy Management (application cluster specification, section 9.2): an appliance that an energy "
            + "manager can make use more or less power, or use it later. What it uses is positive, and what it gives "
            + "negative.",
        features: [
            "kPowerAdjustment": "Its power can be changed for some time.",
            "kPowerForecastReporting": "It tells the power that it will use.",
            "kStateForecastReporting": "It tells what it will do, without the power.",
            "kStartTimeAdjustment": "It can start at another time.", "kPausable": "It can be paused.",
            "kForecastAdjustment": "The steps of its forecast can be changed.",
            "kConstraintBasedAdjustment": "It can plan around a time when power is scarce or plentiful.",
            "kPowerRangeAdjustment": "Its power can be kept between two limits.",
        ],
        attributes: [
            "ESAType": "What it is.", "ESACanGenerate": "Whether it can give energy.",
            "ESAState": "Whether it can be managed now.", "absMinPower": "The least it uses when it is on.",
            "absMaxPower": "The most it uses.",
            "powerAdjustmentCapability": "How its power can change now. `nil` when it can't.",
            "forecast": "What it will do. `nil` when it doesn't know.",
            "optOutState": "What the user doesn't let others manage.",
        ],
        types: [
            "ESATypeEnum": .init(doc: "A kind of appliance." + newer),
            "ESAStateEnum": .init(
                doc: "Whether an appliance can be managed." + newer,
                values: [
                    "kOffline": "Not now.", "kOnline": "It works, and can be managed.",
                    "kPowerAdjustActive": "Someone changed its power.", "kPaused": "Someone paused it.",
                ]),
            "OptOutStateEnum": .init(
                doc: "What a user doesn't let others manage." + newer,
                values: [
                    "kLocalOptOut": "For the good of the home.", "kGridOptOut": "For the good of the grid.",
                    "kOptOut": "Neither.",
                ]),
            "AdjustmentCauseEnum": .init(doc: "What a change is for: the home or the grid." + newer),
            "CauseEnum": .init(
                doc: "Why a change ended." + newer,
                values: ["kUserOptOut": "The user doesn't want it.", "kCancelled": "Who asked for it ended it."]),
            "ForecastUpdateReasonEnum": .init(
                doc: "Why a forecast changed." + newer, values: ["kInternalOptimization": "The appliance decided."]),
            "PowerAdjustReasonEnum": .init(
                doc: "Why the power of an appliance changed." + newer,
                values: [
                    "kNoAdjustment": .init("It didn't.", name: "none"),
                    "kLocalOptimizationAdjustment": .init(name: "localOptimization"),
                    "kGridOptimizationAdjustment": .init(name: "gridOptimization"),
                ]),
            "CostTypeEnum": .init(
                doc: "What a cost is counted in." + newer,
                values: [
                    "kGHGEmissions": "Grams of CO₂, or as much of another gas.",
                    "kComfort": "More is less comfortable.", "kTemperature": "More is farther from the setpoint.",
                ]),
            "CostStruct": .init(
                doc: "What something costs. Less than zero is a gain.",
                fields: [
                    "value": .init(doc: "Without its decimal point."),
                    "decimalPoints": .init(doc: "How many of the digits of ``value`` come after the point."),
                    "currency": .init(doc: "The number of ISO 4217, such as 978 for the euro, for a financial cost."),
                ]),
            "PowerAdjustStruct": .init(doc: "A power that an appliance can go to, and for how long."),
            "PowerAdjustCapabilityStruct": .init(
                doc: "How the power of an appliance can change.",
                fields: [
                    "powerAdjustCapability": .init(name: "ranges"), "cause": .init(doc: "Why it is changed now."),
                ]),
            "ForecastStruct": .init(
                doc: "What an appliance will do, a step after the other.",
                fields: [
                    "forecastID": .init(doc: "It grows each time that the forecast changes."),
                    "activeSlotNumber": .init(doc: "The position in ``slots``. `nil` before the first."),
                    "earliestStartTime": .init(doc: "`nil` inside for now."),
                    "latestEndTime": .init(doc: "When it must be done, such as when a vehicle leaves."),
                    "isPausable": .init(doc: "Whether any of the steps can be paused."),
                    "slots": .init(doc: "10 at most."),
                ]),
            "SlotStruct": .init(
                doc: "A step of a forecast.",
                fields: [
                    "defaultDuration": .init(doc: "What it should take."),
                    "manufacturerESAState": .init(doc: "A number that the maker gives a meaning."),
                    "minPowerAdjustment": .init(doc: "The least that can be asked for."),
                    "maxPowerAdjustment": .init(doc: "The most that can be asked for."),
                    "minDurationAdjustment": .init(doc: "The shortest that can be asked for."),
                    "maxDurationAdjustment": .init(doc: "The longest that can be asked for."),
                ]),
            "SlotAdjustmentStruct": .init(
                doc: "A change to a step of a forecast.",
                fields: ["slotIndex": .init(doc: "The position in the steps of the forecast.")]),
            "ConstraintsStruct": .init(
                doc: "A time when power is scarce or plentiful.",
                fields: [
                    "loadControl": .init(
                        doc: "From -100, to use as little as possible, to 100, to use as much as possible.")
                ]),
            "PowerRangeAdjustStruct": .init(
                doc: "The limits that the power is kept between.",
                fields: ["minPower": .init(doc: "`nil` for no limit."), "maxPower": .init(doc: "`nil` for no limit.")]),
        ],
        commands: [
            "PowerAdjustRequest": .init(
                "Changes the power for some time, within ``powerAdjustmentCapability``."),
            "CancelPowerAdjustRequest": "Goes back to the usual power.",
            "StartTimeAdjustRequest": "Moves a forecast that didn't start yet.",
            "PauseRequest": "Pauses the appliance, if this step of its forecast allows it.",
            "ResumeRequest": "Ends a pause.",
            "ModifyForecastRequest": .init(
                "Changes some steps of a forecast.", fields: ["forecastID": .init(doc: "That of ``forecast`` now.")]),
            "RequestConstraintBasedForecast": "Asks for a forecast around some times.",
            "CancelRequest": "Goes back to the forecast that the appliance would have without the others' changes.",
            "PowerRangeAdjustRequest": .init(
                "Keeps the power between two limits for some time.",
                fields: ["minPower": .init(doc: "`nil` for no limit."), "maxPower": .init(doc: "`nil` for no limit.")]),
            "CancelPowerRangeAdjustRequest": "Removes the limits.",
        ],
        events: [
            "PowerAdjustStart": "Someone changed the power.", "PowerAdjustEnd": "The power is as usual again.",
            "Paused": "Someone paused the appliance.", "Resumed": "The pause ended.",
            "PowerRangeAdjustStart": "Someone set limits to the power.",
            "PowerRangeAdjustEnd": "The power has no limits anymore.",
        ])

    private static let energyPreference = ClusterNotes(
        source: "EnergyPreference",
        doc:
            "Energy Preference (application cluster specification, section 9.7): what the user prefers, such as comfort or "
            + "a low bill." + provisional,
        features: [
            "kEnergyBalance": "The user chooses between two priorities.",
            "kLowPowerModeSensitivity": "The user chooses how soon the device saves power.",
        ],
        attributes: [
            "energyBalances": "The steps from the first of ``energyPriorities`` to the second.",
            "currentEnergyBalance": "The position in ``energyBalances``, from zero.",
            "energyPriorities": "Two opposites, such as comfort and efficiency.",
            "lowPowerModeSensitivities": "What the user can choose, such as when nobody is there.",
            "currentLowPowerModeSensitivity": "The position in ``lowPowerModeSensitivities``, from zero.",
        ],
        types: [
            "EnergyPriorityEnum": .init(doc: "What a user can care for." + newer),
            "BalanceStruct": .init(
                doc: "A step between two opposites.",
                fields: [
                    "step": .init(doc: "From 0 for the first to 100 for the second."),
                    "label": .init(doc: "For people, in the words of the maker."),
                ]),
        ])

    private static let powerTopology = ClusterNotes(
        source: "PowerTopology",
        doc:
            "Power Topology (core specification, section 11.8): which endpoints the electricity of this one goes through.",
        features: [
            "kNodeTopology": "The whole node.", "kTreeTopology": "This endpoint and those below.",
            "kSetTopology": "Those of ``availableEndpoints``.",
            "kDynamicPowerFlow": "Those of ``activeEndpoints``, which change.",
            "kElectricalCircuit": "It is a circuit, such as one of an electrical panel.",
        ],
        attributes: [
            "availableEndpoints": "Those that can take or give power here.",
            "activeEndpoints": "Those that take or give power here now.",
            "electricalCircuitNodes": "What is plugged into the circuit.",
        ],
        types: [
            "CircuitNodeStruct": .init(
                doc: "A device on a circuit.",
                fields: ["label": .init(doc: "For who can't reach the device.")])
        ])

    // MARK: The grid

    private static let electricalGridConditions = ClusterNotes(
        source: "ElectricalGridConditions",
        doc:
            "Electrical Grid Conditions (application cluster specification, section 9.13): how clean the electricity is, "
            + "now and later." + provisional,
        features: ["kForecasting": "It tells what comes next."],
        attributes: [
            "localGenerationAvailable": "Whether the home makes electricity. `nil` when it is unknown.",
            "currentConditions": "`nil` when they are unknown.", "forecastConditions": "In the order of time.",
        ],
        types: [
            "ThreeLevelEnum": .init(doc: "A level." + newer, name: "Level"),
            "ElectricalGridConditionsStruct": .init(
                doc: "How clean the electricity is during a period.", name: "Conditions",
                fields: [
                    "periodEnd": .init(doc: "`nil` when it is unknown."),
                    "gridCarbonIntensity": .init(doc: "In grams of CO₂ for a kilowatt-hour of the grid."),
                    "localCarbonIntensity": .init(
                        doc: "In grams of CO₂ for a kilowatt-hour of the home, with what it makes itself."),
                ]),
        ],
        events: ["CurrentConditionsChanged": "The conditions changed."])

    private static let commodityPrice = ClusterNotes(
        source: "CommodityPrice",
        doc: "Commodity Price (application cluster specification, section 9.9): what energy costs, now and later."
            + provisional,
        features: ["kForecasting": "It tells what comes next."],
        attributes: [
            "tariffUnit": "What a price is for.", "currency": "That of all the prices. `nil` when it is unknown.",
            "currentPrice": "Without its description and its parts, which ``GetDetailedPriceRequest`` gives.",
            "priceForecast": "In the order of time.",
        ],
        types: [
            "TariffUnitEnum": .init(
                doc: "What a price is for." + newer,
                values: [
                    "kKWh": .init("A kilowatt-hour.", name: "kilowattHour"),
                    "kKVAh": .init("A kilovolt-ampere-hour.", name: "kilovoltAmpereHour"),
                ]),
            "CurrencyStruct": .init(
                doc: "A currency, and where the decimal point of its amounts is.",
                fields: [
                    "currency": .init(doc: "The number of ISO 4217, such as 978 for the euro.", name: "code"),
                    "decimalPoints": .init(doc: "How many of the digits of a ``Money`` come after the point."),
                ]),
            "TariffPriceTypeEnum": .init(
                doc: "A kind of price." + newer,
                values: [
                    "kCritical": "For when power is scarce.", "kVirtual": "It isn't on the bill.",
                    "kIncentive": "What the user gets for using less, or at another time.",
                ]),
            "CommodityPriceDetailBitmap": .init(doc: "What to add to a price.", name: "PriceDetail"),
            "CommodityPriceStruct": .init(
                doc: "A price during a period.", name: "Price",
                fields: [
                    "periodEnd": .init(doc: "`nil` when it is unknown."),
                    "priceLevel": .init(doc: "For a supplier that has levels and not prices."),
                    "components": .init(doc: "The parts that ``price`` is the sum of."),
                ]),
            "CommodityPriceComponentStruct": .init(
                doc: "A part of a price.", name: "PriceComponent",
                fields: ["tariffComponentID": .init(doc: "That of a ``CommodityTariff/TariffComponent``.")]),
            "GetDetailedPriceResponse": .init(doc: "The price now."),
            "GetDetailedForecastResponse": .init(doc: "The prices that come."),
        ],
        commands: [
            "GetDetailedPriceRequest": "Asks for the price now, with its details.",
            "GetDetailedForecastRequest": "Asks for the prices that come, with their details.",
        ],
        events: ["PriceChange": "The price changed."])

    private static let commodityTariff = ClusterNotes(
        source: "CommodityTariff",
        doc: "Commodity Tariff (application cluster specification, section 9.12): the contract of a supplier, with its "
            + "calendar and its prices. What has an identifier is named by it elsewhere." + provisional,
        features: [
            "kPricing": "It has prices.", "kFriendlyCredit": "It has times when power isn't cut, whatever is owed.",
            "kAuxiliaryLoad": "It turns loads on and off.", "kPeakPeriod": "It has times when power is scarce.",
            "kPowerThreshold": "It limits the power.",
            "kRandomization": "Its times move, so that not all start at once.",
        ],
        attributes: [
            "tariffInfo": "`nil` without a contract, as for most of what follows.",
            "tariffUnit": .init("What a price is for.", type: "CommodityPrice.TariffUnit"),
            "startDate": "When the calendar starts. Zero for now.",
            "dayEntries": "All the times of day of the calendar.",
            "dayPatterns": "All the kinds of days of the calendar.",
            "calendarPeriods": "In the order of time, such as summer and winter.",
            "individualDays": "The days that are not like the others, such as holidays.",
            "currentDayEntryDate": "When ``currentDayEntry`` started.",
            "nextDayEntryDate": "When ``nextDayEntry`` starts.",
            "currentTariffComponents": "Those of now.", "nextTariffComponents": "Those of ``nextDayEntry``.",
            "defaultRandomizationOffset": "In seconds.",
        ],
        types: [
            "TariffInformationStruct": .init(
                doc: "What a contract is.",
                fields: [
                    "currency": .init(doc: "That of all the prices.", type: "CommodityPrice.Currency"),
                    "blockMode": .init(doc: "What the thresholds of the components count."),
                ]),
            "BlockModeEnum": .init(
                doc: "What the threshold of a component counts." + newer,
                values: [
                    "kNoBlock": .init("There is no threshold.", name: "none"),
                    "kCombined": "What was used with any component.",
                    "kIndividual": "What was used with this component.",
                ]),
            "DayEntryStruct": .init(
                doc: "A time of day.",
                fields: [
                    "startTime": .init(doc: "In minutes since midnight."),
                    "duration": .init(doc: "In minutes. Until the next one if it is absent."),
                    "randomizationOffset": .init(doc: "In seconds."),
                ]),
            "DayEntryRandomizationTypeEnum": .init(
                doc: "How a time moves." + newer,
                values: ["kFixed": "By the offset.", "kRandom": "At random, up to the offset."]),
            "DayPatternStruct": .init(
                doc: "What some days of the week are like.",
                fields: ["daysOfWeek": .init(doc: "None for days that come in turn, whatever the week.")]),
            "DayPatternDayOfWeekBitmap": .init(doc: "Days of the week."),
            "CalendarPeriodStruct": .init(
                doc: "A part of the year.",
                fields: [
                    "startDate": .init(doc: "`nil` for now."),
                    "dayPatternIDs": .init(doc: "What its days are like."),
                ]),
            "DayStruct": .init(doc: "A day that is not like the others."),
            "DayTypeEnum": .init(doc: "What is particular about a day." + newer),
            "TariffPeriodStruct": .init(doc: "Which components apply, and when."),
            "TariffComponentStruct": .init(
                doc: "What applies during a period, such as a price.",
                fields: [
                    "price": .init(doc: "`nil` inside when it isn't known yet."),
                    "friendlyCredit": .init(doc: "Whether power isn't cut, whatever is owed."),
                    "powerThreshold": .init(type: "MeterIdentification.PowerThreshold"),
                    "threshold": .init(
                        doc: "Up to how much was used, in the unit of ``tariffUnit``. `nil` for no limit."),
                    "predicted": .init(doc: "Whether it can still change."),
                    "externalID": .init(doc: "That of the supplier."),
                ]),
            "TariffPriceStruct": .init(
                doc: "A price.",
                fields: [
                    "priceType": .init(type: "CommodityPrice.TariffPriceType"),
                    "priceLevel": .init(doc: "For a supplier that has levels and not prices."),
                ]),
            "AuxiliaryLoadSwitchSettingsStruct": .init(
                doc: "What a switch of the meter does.", fields: ["number": .init(doc: "That of the switch.")]),
            "AuxiliaryLoadSettingEnum": .init(
                doc: "What a switch does." + newer, values: ["kNone": "As it wants."]),
            "PeakPeriodStruct": .init(
                doc: "A time when power is scarce.", fields: ["peakPeriod": .init(doc: "Its number.", name: "number")]),
            "PeakPeriodSeverityEnum": .init(doc: "How scarce power is." + newer),
            "GetTariffComponentResponse": .init(doc: "A component, and when it applies."),
            "GetDayEntryResponse": .init(doc: "A time of day."),
        ],
        commands: [
            "GetTariffComponent": "Asks for a component, even one that the attributes don't have anymore.",
            "GetDayEntry": "Asks for a time of day, even one that the attributes don't have anymore.",
        ])

    private static let commodityMetering = ClusterNotes(
        source: "CommodityMetering",
        doc:
            "Commodity Metering (application cluster specification, section 9.11): what was used, for each part of the "
            + "contract." + provisional,
        attributes: [
            "meteredQuantity": "`nil` when it is unknown, as for the others.",
            "meteredQuantityTimestamp": "When ``meteredQuantity`` was read.",
            "tariffUnit": .init("What the quantities are in.", type: "CommodityPrice.TariffUnit"),
            "maximumMeteredQuantities": "How many quantities there can be.",
        ],
        types: [
            "MeteredQuantityStruct": .init(
                doc: "What was used.",
                fields: [
                    "tariffComponentIDs": .init(doc: "With which ``CommodityTariff/TariffComponent``."),
                    "quantity": .init(doc: "In the unit of ``tariffUnit``."),
                ])
        ])

    private static let meterIdentification = ClusterNotes(
        source: "MeterIdentification",
        doc: "Meter Identification (application cluster specification, section 9.10): the meter of a supplier."
            + provisional,
        features: ["kPowerThreshold": "It tells the most power that the home can use."],
        attributes: [
            "meterType": "`nil` when it is unknown, as for the others.",
            "pointOfDelivery": "What the supplier calls this home.",
            "protocolVersion": "That of the meter, and not of Matter.",
            "powerThreshold": "The most power that the home can use.",
        ],
        types: [
            "MeterTypeEnum": .init(doc: "Whose meter it is." + newer),
            "PowerThresholdStruct": .init(doc: "The most power that a home can use."),
            "PowerThresholdSourceEnum": .init(doc: "Who limits the power." + newer),
        ])
}
