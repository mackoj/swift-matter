extension Generator {
    static let lights = [onOff, levelControl, colorControl]

    private static let onOff = ClusterNotes(
        source: "OnOff",
        module: .matter,
        doc: "On/Off (application cluster specification, section 1.5).",
        features: [
            "kLighting": "The light can turn off by itself, and start as its owner chose.",
            "kDeadFrontBehavior": "The device looks off when it is, panel and all.",
            "kOffOnly": "It can only be turned off from a distance.",
        ],
        attributes: [
            "globalSceneControl": "Whether the next ``OffWithEffect`` stores the scene.",
            "onTime": .init("How long until the light turns off, or zero for never.", type: "TenthsOfSecond"),
            "offWaitTime": .init("How long ``OnWithTimedOff`` leaves the light off.", type: "TenthsOfSecond"),
            "startUpOnOff": .init(
                "After a power cut: 0 for off, 1 for on, 2 for the contrary of before, `nil` for the same as before.",
                type: "UInt8"),
        ],
        commands: [
            "Off": "Turns it off.",
            "On": "Turns it on.",
            "Toggle": "Turns it off if it is on, and on if it is off.",
            "OffWithEffect": .init(
                "Turns the light off, in a way of its own if it has one.",
                fields: [
                    "effectIdentifier": .init(
                        doc: "0 to fade, 1 to brighten first, as a light bulb that dies.", name: "effect",
                        type: "UInt8", initial: "0"),
                    "effectVariant": .init(name: "variant", initial: "0"),
                ]),
            "OnWithRecallGlobalScene": "Turns the light on as it was before ``OffWithEffect``.",
            "OnWithTimedOff": .init(
                "Turns the light on for a while, as a presence sensor does.",
                fields: [
                    "onOffControl": .init(
                        doc: "Does nothing to a light that is off.", name: "onlyWhenOn", initial: "false",
                        comesLast: true, form: .flag),
                    "onTime": .init(type: "TenthsOfSecond"),
                    "offWaitTime": .init(
                        doc: "How long the same command leaves the light off once it turned off.",
                        type: "TenthsOfSecond", initial: ".zero"),
                ]),
        ])

    private static let levelControl = ClusterNotes(
        source: "LevelControl",
        module: .matter,
        doc: "Level Control (application cluster specification, section 1.6): a light's brightness, from 1 to 254.",
        features: [
            "kOnOff": "The level depends on whether the device is on.",
            "kLighting": "The level is a brightness, from 1 to 254.",
            "kFrequency": "The level can be a frequency.",
        ],
        attributes: [
            "remainingTime": .init("How long until the end of the change under way.", type: "TenthsOfSecond"),
            "options": .init(type: "UInt8"),
            "onOffTransitionTime": .init(
                "How long the light takes to turn on or off, unless ``onTransitionTime`` or ``offTransitionTime`` says.",
                type: "TenthsOfSecond"),
            "onLevel": "The level of a light that turns on, or `nil` for the same as before.",
            "onTransitionTime": .init(
                "How long the light takes to turn on, or `nil` for ``onOffTransitionTime``.", type: "TenthsOfSecond"),
            "offTransitionTime": .init(
                "How long the light takes to turn off, or `nil` for ``onOffTransitionTime``.", type: "TenthsOfSecond"),
            "defaultMoveRate": "The levels a second of a ``Move`` that gives no rate.",
            "startUpCurrentLevel":
                "The level after a power cut, 0 for the lowest, or `nil` for the same as before.",
        ],
        types: [
            "MoveModeEnum": .init(doc: "Which way the level goes.", name: "Direction", isClosed: true),
            "StepModeEnum": .init(sameAs: "MoveModeEnum"),
        ],
        fields: [
            "transitionTime": .init(doc: "`nil` for the device's own pace.", type: "TenthsOfSecond"),
            "moveMode": .init(name: "direction", isUnlabeled: true),
            "stepMode": .init(name: "direction", isUnlabeled: true),
            "stepSize": .init(doc: "From 1.", name: "size"),
            "rate": .init(doc: "Levels a second, from 1, or `nil` for the device's own pace."),
            "optionsMask": .zero,
            "optionsOverride": .zero,
        ],
        commands: [
            "MoveToLevel": "Changes the level of a light that is on.",
            "Move": "Changes the level of a light that is on until it ends or ``Stop``.",
            "Step": "Changes the level of a light that is on by some amount.",
            "Stop": "Leaves the light as bright as it is.",
            "MoveToLevelWithOnOff": "Changes the level, and turns the light on, or off at the lowest level.",
            "MoveWithOnOff":
                "Changes the level and turns the light on, or off at the lowest level, until it ends or ``StopWithOnOff``.",
            "StepWithOnOff": "Changes the level and turns the light on, or off at the lowest level, by some amount.",
            "StopWithOnOff": "Leaves the light as bright as it is, even one that is off.",
            "MoveToClosestFrequency": "Changes the frequency to the nearest that the device has.",
        ])

    private static let colorControl = ClusterNotes(
        source: "ColorControl",
        module: .matter,
        doc: "Color Control (application cluster specification, section 3.2).",
        features: [
            "kEnhancedHue": "A hue of 16 bits.",
            "kColorLoop": "The color can go round by itself.",
        ],
        attributes: [
            "currentHue":
                "From 0 to 254, all around the circle: 0 is red, a third is green and two thirds are blue.",
            "currentSaturation": "From 0 for white to 254.",
            "remainingTime": .init("How long until the end of the change under way.", type: "TenthsOfSecond"),
            "currentX": "CIE 1931, in 65536ths.",
            "currentY": "CIE 1931, in 65536ths.",
            "driftCompensation": "How the light keeps its colors true as it ages.",
            "colorTemperatureMireds": "The warmth of the white: a million divided by kelvins.",
            "colorMode": "Which attributes tell the color. The others may be out of date.",
            "options": .init(type: "UInt8"),
            "enhancedCurrentHue": "The hue in 65536ths of the circle.",
            "enhancedColorMode": "The same as ``colorMode``, but for lights with the finer hue.",
            "colorLoopActive": "1 while the color goes round by itself.",
            "colorLoopDirection": "0 when the hue goes down, 1 when it goes up.",
            "colorLoopTime": .init("How long the color takes to go all around.", type: "WholeSeconds"),
            "colorCapabilities": .init(
                "The same bits as the feature map: 0 for hue and saturation, 3 for x and y, 4 for color temperature.",
                type: "UInt16"),
            "colorTempPhysicalMinMireds": "The coldest white the light can make.",
            "colorTempPhysicalMaxMireds": "The warmest white the light can make.",
            "coupleColorTempToLevelMinMireds":
                "The white at full brightness, when the white follows the brightness.",
            "startUpColorTemperatureMireds": "The white after a power cut, or `nil` for the same color as before.",
        ],
        types: [
            "EnhancedColorModeEnum": .init(
                doc: "The form in which a light was last given its color.", name: "Mode", isClosed: true,
                values: [
                    "kCurrentHueAndCurrentSaturation": .init(name: "hueAndSaturation"),
                    "kCurrentXAndCurrentY": .init(name: "xy"),
                    "kColorTemperatureMireds": .init(name: "temperature"),
                    "kEnhancedCurrentHueAndCurrentSaturation": .init(
                        "A hue of 16 bits, which this library's own lights don't have.",
                        name: "enhancedHueAndSaturation"),
                ]),
            "ColorModeEnum": .init(sameAs: "EnhancedColorModeEnum"),
            "DirectionEnum": .init(doc: "The way around the circle of hues.", name: "HueDirection", isClosed: true),
            "MoveModeEnum": .init(
                doc: "Which way a color moves, until it is stopped.", name: "Movement", isClosed: true),
            "StepModeEnum": .init(doc: "Which way a step goes.", name: "Direction", isClosed: true),
            "UpdateFlagsBitmap": .init(
                doc: "The fields of ``ColorLoopSet`` that count.", name: "LoopFields",
                values: [
                    "kUpdateAction": .init(name: "action"),
                    "kUpdateDirection": .init(name: "direction"),
                    "kUpdateTime": .init(name: "time"),
                    "kUpdateStartHue": .init(name: "startHue"),
                ]),
            "ColorLoopActionEnum": .init(
                doc: "What ``ColorLoopSet`` does. Others may come from a newer device.", name: "LoopAction",
                values: [
                    "kDeactivate": .init(name: "stop"),
                    "kActivateFromColorLoopStartEnhancedHue": .init(
                        "From ``colorLoopStartEnhancedHue``.", name: "startFromStartHue"),
                    "kActivateFromEnhancedCurrentHue": .init(
                        "From ``enhancedCurrentHue``.", name: "startFromCurrentHue"),
                ]),
            "ColorLoopDirectionEnum": .init(
                doc: "Which way the color goes round. Others may come from a newer device.", name: "LoopDirection",
                values: ["kDecrement": .init(name: "down"), "kIncrement": .init(name: "up")]),
        ],
        fields: [
            "transitionTime": .init(type: "TenthsOfSecond", initial: ".zero"),
            "hue": .init(doc: "Up to 254."),
            "enhancedHue": .init(doc: "In 65536ths of the circle.", name: "hue"),
            "saturation": .init(doc: "Up to 254."),
            "direction": .init(initial: ".shortest"),
            "moveMode": .init(name: "movement", isUnlabeled: true),
            "stepMode": .init(name: "direction", isUnlabeled: true),
            "stepSize": .init(doc: "From 1.", name: "size"),
            "rate": .init(initial: "0"),
            "colorTemperatureMinimumMireds": .init(
                doc: "Mireds to stop at, or 0 for the light's own limit.", name: "minimum", initial: "0"),
            "colorTemperatureMaximumMireds": .init(
                doc: "Mireds to stop at, or 0 for the light's own limit.", name: "maximum", initial: "0"),
            "optionsMask": .zero,
            "optionsOverride": .zero,
        ],
        commands: [
            "MoveToHue": "Changes the hue alone.",
            "MoveHue": .init(
                "Changes the hue, round and round, until ``StopMoveStep``.",
                fields: ["rate": .init(doc: "Hues a second, from 1.")]),
            "StepHue": .init(
                "Changes the hue by some amount, past the end of the circle if need be.",
                fields: ["transitionTime": .init(doc: "This command has no room for more than 25.5 seconds.")]),
            "MoveToSaturation": "Changes the saturation alone.",
            "MoveSaturation": .init(
                "Changes the saturation until it ends or ``StopMoveStep``.",
                fields: ["rate": .init(doc: "Saturations a second, from 1.")]),
            "StepSaturation": .init(
                "Changes the saturation by some amount.",
                fields: ["transitionTime": .init(doc: "This command has no room for more than 25.5 seconds.")]),
            "MoveToHueAndSaturation": "Changes the color, the hue by the shortest way.",
            "MoveToColor": .init(
                "Changes the color to a point of the CIE 1931 diagram.",
                fields: [
                    "colorX": .init(doc: "In 65536ths, up to 0xfeff.", name: "x"),
                    "colorY": .init(doc: "In 65536ths, up to 0xfeff.", name: "y"),
                ]),
            "MoveColor": .init(
                "Moves the color in the CIE 1931 diagram until its edges or ``StopMoveStep``. Two zeros stop it.",
                fields: [
                    "rateX": .init(doc: "65536ths a second."), "rateY": .init(doc: "65536ths a second."),
                ]),
            "StepColor": .init(
                "Moves the color in the CIE 1931 diagram by some amount.",
                fields: [
                    "stepX": .init(doc: "In 65536ths.", name: "x"), "stepY": .init(doc: "In 65536ths.", name: "y"),
                ]),
            "MoveToColorTemperature": .init(
                "Makes the light white, as warm as asked, or as near as the light can.",
                fields: [
                    "colorTemperatureMireds": .init(
                        doc: "A million divided by kelvins, up to 0xfeff: more is warmer.", name: "mireds")
                ]),
            "EnhancedMoveToHue": "Changes the hue alone, for a light with the finer hue.",
            "EnhancedMoveHue": .init(
                "Changes the finer hue, round and round, until ``StopMoveStep``.",
                fields: ["rate": .init(doc: "65536ths of the circle a second, from 1.")]),
            "EnhancedStepHue": .init(
                "Changes the finer hue by some amount, past the end of the circle if need be.",
                fields: ["stepSize": .init(doc: "In 65536ths of the circle, from 1.")]),
            "EnhancedMoveToHueAndSaturation": "Changes the color, the finer hue by the shortest way.",
            "ColorLoopSet": .init(
                "Starts, changes or stops the color going round by itself.",
                fields: [
                    "updateFlags": .init(doc: "Which of the others count.", name: "fields", isUnlabeled: true),
                    "action": .init(initial: ".stop"),
                    "direction": .init(initial: ".up"),
                    "time": .init(
                        doc: "How long the color takes to go all around.", type: "WholeSeconds", initial: ".zero"),
                    "startHue": .init(doc: "In 65536ths of the circle.", initial: "0"),
                ]),
            "StopMoveStep": "Leaves the color as it is.",
            "MoveColorTemperature": .init(
                "Makes the white warmer, which is up, or colder, until a limit or ``StopMoveStep``.",
                fields: ["rate": .init(doc: "Mireds a second, from 1.")]),
            "StepColorTemperature": .init(
                "Makes the white warmer, which is up, or colder, by some amount.",
                fields: ["stepSize": .init(doc: "In mireds, from 1.")]),
        ])
}
