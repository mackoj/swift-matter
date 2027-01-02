extension Generator {
    /// The semantic tags of the specification (standard namespaces document), which the SDK only has in part. Their numbers
    /// and names are also in matter.js (Apache License 2.0).
    static let tagNames: [(namespace: Int, name: String, tags: [Int: String])] = [
        (
            0x01, "Closure",
            [
                0: "Opening", 1: "Closing", 2: "Stop",
            ]
        ),
        (
            0x02, "Compass Direction",
            [
                0: "Northward", 1: "North Eastward", 2: "Eastward", 3: "South Eastward", 4: "Southward",
                5: "South Westward", 6: "Westward", 7: "North Westward",
            ]
        ),
        (
            0x03, "Compass Location",
            [
                0: "North", 1: "North East", 2: "East", 3: "South East", 4: "South", 5: "South West", 6: "West",
                7: "North West",
            ]
        ),
        (
            0x04, "Direction",
            [
                0: "Upward", 1: "Downward", 2: "Leftward", 3: "Rightward", 4: "Forward", 5: "Backward",
            ]
        ),
        (
            0x05, "Level",
            [
                0: "Low", 1: "Medium", 2: "High",
            ]
        ),
        (
            0x06, "Location",
            [
                0: "Indoor", 1: "Outdoor", 2: "Inside", 3: "Outside", 4: "Zone",
            ]
        ),
        (
            0x07, "Number",
            [
                0: "Zero", 1: "One", 2: "Two", 3: "Three", 4: "Four", 5: "Five", 6: "Six", 7: "Seven", 8: "Eight",
                9: "Nine", 10: "Ten", 11: "Eleven", 12: "Twelve", 13: "Thirteen", 14: "Fourteen", 15: "Fifteen",
                16: "Sixteen", 17: "Seventeen", 18: "Eighteen", 19: "Nineteen", 20: "Twenty", 21: "Twenty One",
                22: "Twenty Two", 23: "Twenty Three", 24: "Twenty Four", 25: "Twenty Five", 26: "Twenty Six",
                27: "Twenty Seven", 28: "Twenty Eight", 29: "Twenty Nine", 30: "Thirty",
            ]
        ),
        (
            0x08, "Position",
            [
                0: "Left", 1: "Right", 2: "Top", 3: "Bottom", 4: "Middle", 5: "Row", 6: "Column",
            ]
        ),
        (
            0x0a, "Electrical Measurement",
            [
                0: "DC", 1: "AC", 2: "AC Phase 1", 3: "AC Phase 2", 4: "AC Phase 3",
            ]
        ),
        (
            0x0b, "Commodity Tariff Chronology",
            [
                0: "Current", 1: "Previous", 2: "Upcoming",
            ]
        ),
        (
            0x0d, "Commodity Tariff Commodity",
            [
                0: "Electrical Energy"
            ]
        ),
        (
            0x0e, "Laundry",
            [
                0: "Normal", 1: "Light Dry", 2: "Extra Dry", 3: "No Dry",
            ]
        ),
        (
            0x0f, "Power Source",
            [
                0: "Unknown", 1: "Grid", 2: "Solar", 3: "Battery", 4: "EV",
            ]
        ),
        (
            0x10, "Area",
            [
                0: "Aisle", 1: "Attic", 2: "Back Door", 3: "Back Yard", 4: "Balcony", 5: "Ballroom", 6: "Bathroom",
                7: "Bedroom", 8: "Border", 9: "Boxroom", 10: "Breakfast Room", 11: "Carport", 12: "Cellar",
                13: "Cloakroom", 14: "Closet", 15: "Conservatory", 16: "Corridor", 17: "Craft Room", 18: "Cupboard",
                19: "Deck", 20: "Den", 21: "Dining", 22: "Drawing Room", 23: "Dressing Room", 24: "Driveway",
                25: "Elevator", 26: "Ensuite", 27: "Entrance", 28: "Entryway", 29: "Family Room", 30: "Foyer",
                31: "Front Door", 32: "Front Yard", 33: "Game Room", 34: "Garage", 35: "Garage Door", 36: "Garden",
                37: "Garden Door", 38: "Guest Bathroom", 39: "Guest Bedroom", 41: "Guest Room", 42: "Gym",
                43: "Hallway", 44: "Hearth Room", 45: "Kids Room", 46: "Kids Bedroom", 47: "Kitchen",
                49: "Laundry Room", 50: "Lawn", 51: "Library", 52: "Living Room", 53: "Lounge", 54: "Media Room",
                55: "Mud Room", 56: "Music Room", 57: "Nursery", 58: "Office", 59: "Outdoor Kitchen", 60: "Outside",
                61: "Pantry", 62: "Parking Lot", 63: "Parlor", 64: "Patio", 65: "Play Room", 66: "Pool Room",
                67: "Porch", 68: "Primary Bathroom", 69: "Primary Bedroom", 70: "Ramp", 71: "Reception Room",
                72: "Recreation Room", 74: "Roof", 75: "Sauna", 76: "Scullery", 77: "Sewing Room", 78: "Shed",
                79: "Side Door", 80: "Side Yard", 81: "Sitting Room", 82: "Snug", 83: "Spa", 84: "Staircase",
                85: "Steam Room", 86: "Storage Room", 87: "Studio", 88: "Study", 89: "Sun Room", 90: "Swimming Pool",
                91: "Terrace", 92: "Utility Room", 93: "Ward", 94: "Workshop", 95: "Toilet",
            ]
        ),
        (
            0x11, "Landmark",
            [
                0: "Air Conditioner", 1: "Air Purifier", 2: "Back Door", 3: "Bar Stool", 4: "Bath Mat", 5: "Bathtub",
                6: "Bed", 7: "Bookshelf", 8: "Chair", 9: "Christmas Tree", 10: "Coat Rack", 11: "Coffee Table",
                12: "Cooking Range", 13: "Couch", 14: "Countertop", 15: "Cradle", 16: "Crib", 17: "Desk",
                18: "Dining Table", 19: "Dishwasher", 20: "Door", 21: "Dresser", 22: "Laundry Dryer", 23: "Fan",
                24: "Fireplace", 25: "Freezer", 26: "Front Door", 27: "High Chair", 28: "Kitchen Island", 29: "Lamp",
                30: "Litter Box", 31: "Mirror", 32: "Nightstand", 33: "Oven", 34: "Pet Bed", 35: "Pet Bowl",
                36: "Pet Crate", 37: "Refrigerator", 38: "Scratching Post", 39: "Shoe Rack", 40: "Shower",
                41: "Side Door", 42: "Sink", 43: "Sofa", 44: "Stove", 45: "Table", 46: "Toilet", 47: "Trash Can",
                48: "Laundry Washer", 49: "Window", 50: "Wine Cooler",
            ]
        ),
        (
            0x12, "Relative Position",
            [
                0: "Under", 1: "Next To", 2: "Around", 3: "On", 4: "Above", 5: "Front Of", 6: "Behind",
            ]
        ),
        (
            0x13, "Commodity Tariff Flow",
            [
                0: "Import", 1: "Export",
            ]
        ),
        (
            0x41, "Refrigerator",
            [
                0: "Refrigerator", 1: "Freezer",
            ]
        ),
        (
            0x42, "Room Air Conditioner",
            [
                0: "Evaporator", 1: "Condenser",
            ]
        ),
        (
            0x43, "Switches",
            [
                0: "On", 1: "Off", 2: "Toggle", 3: "Up", 4: "Down", 5: "Next", 6: "Previous", 7: "Enter", 8: "Custom",
                9: "Open", 10: "Close", 11: "Stop",
            ]
        ),
        (
            0x44, "Closure",
            [
                0: "Covering", 1: "Window", 2: "Barrier", 3: "Cabinet", 4: "Gate", 5: "Garage Door", 6: "Door",
            ]
        ),
        (
            0x45, "Closure Panel",
            [
                0: "Lift", 1: "Tilt", 2: "Sliding", 3: "Rotate",
            ]
        ),
        (
            0x46, "Closure Covering",
            [
                0: "Blind", 1: "Awning", 2: "Shutter", 3: "Venetian", 4: "Curtain",
            ]
        ),
        (
            0x47, "Closure Window",
            [
                0: "Roof", 1: "Facade",
            ]
        ),
        (
            0x48, "Closure Cabinet",
            [
                0: "Cabinet Door", 1: "Drawer", 2: "Flap",
            ]
        ),
    ]
}
