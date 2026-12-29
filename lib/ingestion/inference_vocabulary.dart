/// Word lists the metadata rules look for. Extend these as real documents
/// turn up names the app doesn't know.
library;

/// Matched as whole words, either exactly as written here or in ALL CAPS, so
/// that "Ring" doesn't match "the ring on the hose".
const knownBrands = <String>[
  'AEG', 'AO Smith', 'Amana', 'American Standard', 'Anker', 'Apple', 'Ariens',
  'Asko', 'Asus', 'Beko', 'Bissell', 'Black+Decker', 'Blackstone', 'Blomberg',
  'Bosch', 'Bose', 'Bradford White', 'Breville', 'Briggs & Stratton',
  'Broan', 'Brother', 'Canon', 'Carrier', 'Chamberlain', 'Champion', 'Char-Broil',
  'Coleman', 'Craftsman', 'Cub Cadet', 'Cuisinart', 'Daikin', 'DeLonghi',
  'Dell', 'Delta', 'DeWalt', 'Dometic', 'Dremel', 'Dyson', 'EGO', 'Echo',
  'Ecobee', 'Electrolux', 'Epson', 'Eufy', 'Fisher & Paykel', 'Fisher-Price',
  'Frigidaire', 'Fujitsu', 'GE', 'Gaggenau', 'Garmin', 'Generac', 'Genie',
  'Goodman', 'Google Nest', 'Graco', 'Greenworks', 'Haier', 'Hamilton Beach',
  'Hayward', 'Hisense', 'Hitachi', 'Honda', 'Honeywell', 'Hoover', 'Hotpoint',
  'Husqvarna', 'IKEA', 'Instant Pot', 'iRobot', 'JBL', 'Jenn-Air', 'JennAir',
  'John Deere', 'KitchenAid', 'Kenmore', 'Keurig', 'Kohler', 'Kubota', 'LG',
  'Lennox', 'Lenovo', 'LiftMaster', 'Logitech', 'Makita', 'Maytag', 'Miele',
  'Milwaukee', 'Mitsubishi Electric', 'Moen', 'Motorola', 'Netgear', 'Nikon',
  'Ninja', 'Nintendo', 'Panasonic', 'Philips', 'Pioneer', 'Pit Boss',
  'Renogy', 'Rheem', 'Ridgid', 'Ring', 'Roborock', 'Roku', 'Ryobi', 'Samsung',
  'Schlage', 'Sharp', 'Shark', 'Siemens', 'Signature Kitchen Suite', 'Singer',
  'Sonos', 'Sony', 'Speed Queen', 'Stihl', 'Sub-Zero', 'TCL', 'TP-Link',
  'Thermador', 'Thule', 'Toro', 'Toshiba', 'Traeger', 'Trane', 'Troy-Bilt',
  'Viking', 'Vitamix', 'Vizio', 'Weber', 'Whirlpool', 'Winnebago', 'Wolf',
  'Worx', 'Yamaha', 'Yeti', 'Zojirushi',
];

/// Product types, matched in any case, singular or plural.
const productTypes = <String>[
  'Air Conditioner', 'Air Fryer', 'Air Purifier', 'Blender', 'Camera',
  'Ceiling Fan', 'Chainsaw', 'Circular Saw', 'Clothes Dryer', 'Coffee Maker',
  'Cooktop', 'Dehumidifier', 'Dishwasher', 'Doorbell', 'Drill', 'Dryer',
  'Espresso Machine', 'Faucet', 'Food Processor', 'Freezer', 'Furnace',
  'Garage Door Opener', 'Garbage Disposal', 'Gas Grill', 'Generator', 'Grill',
  'Headphones', 'Heat Pump', 'Humidifier', 'Lawn Mower', 'Leaf Blower',
  'Microwave Oven', 'Microwave', 'Mixer', 'Monitor', 'Oven', 'Pressure Cooker',
  'Pressure Washer', 'Printer', 'Range Hood', 'Range', 'Refrigerator',
  'Robot Vacuum', 'Router', 'Sewing Machine', 'Smoke Alarm', 'Smoke Detector',
  'Snow Blower', 'Soundbar', 'Speaker', 'Stroller', 'Sump Pump', 'Table Saw',
  'Television', 'Tent', 'Thermostat', 'Toaster Oven', 'Toaster', 'Tractor',
  'Trimmer', 'Vacuum Cleaner', 'Vacuum', 'Washer', 'Washing Machine',
  'Water Heater', 'Water Softener',
];

/// Kinds of place, most specific first. A name followed by one of these is
/// taken to be the area's name.
const areaTypes = <String>[
  'National Scenic Trail', 'National Historic Trail', 'National Recreation Area',
  'National Wildlife Refuge', 'National Historical Park', 'National Conservation Area',
  'National Grassland', 'National Lakeshore', 'National Monument',
  'National Preserve', 'National Seashore', 'National Forest', 'National Park',
  'State Recreation Area', 'State Natural Area', 'State Forest', 'State Park',
  'State Beach', 'Provincial Park', 'Regional Park', 'County Park',
  'Metropolitan Park', 'Memorial Park', 'City Park', 'Wildlife Management Area',
  'Wildlife Refuge', 'Wilderness Area', 'Wilderness', 'Nature Preserve',
  'Nature Center', 'Forest Preserve', 'Conservation Area', 'Recreation Area',
  'Ski Resort', 'Ski Area', 'Campground', 'Trail System', 'Loop Trail',
  'Rail Trail', 'Greenway', 'Trail',
];

const usStates = <String, String>{
  'AL': 'Alabama', 'AK': 'Alaska', 'AZ': 'Arizona', 'AR': 'Arkansas',
  'CA': 'California', 'CO': 'Colorado', 'CT': 'Connecticut', 'DE': 'Delaware',
  'FL': 'Florida', 'GA': 'Georgia', 'HI': 'Hawaii', 'ID': 'Idaho',
  'IL': 'Illinois', 'IN': 'Indiana', 'IA': 'Iowa', 'KS': 'Kansas',
  'KY': 'Kentucky', 'LA': 'Louisiana', 'ME': 'Maine', 'MD': 'Maryland',
  'MA': 'Massachusetts', 'MI': 'Michigan', 'MN': 'Minnesota',
  'MS': 'Mississippi', 'MO': 'Missouri', 'MT': 'Montana', 'NE': 'Nebraska',
  'NV': 'Nevada', 'NH': 'New Hampshire', 'NJ': 'New Jersey',
  'NM': 'New Mexico', 'NY': 'New York', 'NC': 'North Carolina',
  'ND': 'North Dakota', 'OH': 'Ohio', 'OK': 'Oklahoma', 'OR': 'Oregon',
  'PA': 'Pennsylvania', 'RI': 'Rhode Island', 'SC': 'South Carolina',
  'SD': 'South Dakota', 'TN': 'Tennessee', 'TX': 'Texas', 'UT': 'Utah',
  'VT': 'Vermont', 'VA': 'Virginia', 'WA': 'Washington',
  'WV': 'West Virginia', 'WI': 'Wisconsin', 'WY': 'Wyoming',
};

/// Phrases that identify a document role, checked in this order. A role is
/// only suggested if the category actually offers it.
const rolePhrases = <String, List<String>>{
  'Receipt': ['receipt', 'invoice', 'order confirmation'],
  'Quick Start': ['quick start', 'quick guide', 'quick reference', 'quick setup'],
  'Parts': ['parts list', 'parts diagram', 'parts catalog', 'parts manual',
      'illustrated parts', 'replacement parts'],
  'Manual': ['manual', 'user guide', "owner's guide", 'use and care',
      'use & care', 'instructions', 'instruction book'],
  'Warranty': ['warranty'],
  'Regulations': ['regulations', 'rules and regulations', 'park rules'],
  'Brochure': ['brochure', 'visitor guide', 'park guide'],
  'Trail Map': ['trail map', 'trails map', 'trail guide', 'hiking map', 'trail'],
  'Map': ['map'],
};

/// Words that hint at each built-in category, by its preset key.
const categoryHints = <String, List<String>>{
  'manuals': ['manual', "owner's manual", 'user manual', 'instruction manual',
      'service manual', 'parts manual', 'user guide', 'quick start',
      'installation', 'instructions', 'warranty',
      'serial number', 'model number', 'troubleshooting', 'operating',
      'appliance', 'product', 'parts'],
  'maps': ['trail', 'trailhead', 'park', 'map', 'campground', 'camping',
      'picnic area', 'forest', 'wilderness', 'hiking', 'boat launch',
      'visitor center', 'ranger station', 'scenic', 'contour interval',
      'legend', 'miles', 'river', 'lake'],
};
