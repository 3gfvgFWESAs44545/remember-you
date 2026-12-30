// Generated from the Remember You icon set v2. 24x24 grid, stroke 1.8, round caps and joins.
// Draw with path_drawing's parseSvgPathData (pub.dev/packages/path_drawing) in a CustomPainter.

import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';

import 'festive_art.dart';
import 'painted_tile.dart';
import 'palette.dart';

class RyIcon {
  const RyIcon(this.ink, this.tint, this.paths);
  final Color ink;
  final Color tint;
  final List<String> paths;
}

const ryIcons = <String, RyIcon>{
  // Car insurance (Life admin) replaces admin-car-insurance.jpg
  'car-insurance': RyIcon(Color(0xFF8A6512), Color(0xFFF6EACB), [
    'M3.5 16.5v-3.8A1.7 1.7 0 0 1 5.2 11h13.6a1.7 1.7 0 0 1 1.7 1.7v3.8a1 1 0 0 1-1 1h-15a1 1 0 0 1-1-1z',
    'M5.5 11l1.7-4.2A1.8 1.8 0 0 1 8.9 5.6h6.2a1.8 1.8 0 0 1 1.7 1.2L18.5 11',
    'M6.5 17.5v2M17.5 17.5v2M7 14.2h1.5M15.5 14.2H17',
  ]),
  // MOT (Life admin) replaces admin-mot.jpg
  'mot': RyIcon(Color(0xFF8A6512), Color(0xFFF6EACB), [
    'M14.8 5.2a4.3 4.3 0 0 0-5.6 5.4L3.9 15.9a2 2 0 0 0 2.8 2.8l5.3-5.3a4.3 4.3 0 0 0 5.4-5.6l-2.6 2.6-2.3-.5-.5-2.3z',
  ]),
  // Vehicle tax (Life admin) replaces admin-vehicle-tax.jpg
  'vehicle-tax': RyIcon(Color(0xFF8A6512), Color(0xFFF6EACB), [
    'M6 3h12v18l-2-1.4-2 1.4-2-1.4-2 1.4-2-1.4L6 21z',
    'M14.3 8.3a2 2 0 0 0-3.6 1.2v5.3c0 .6-.4 1.2-1 1.2h5',
    'M9.3 12.2h3.6',
  ]),
  // Boiler service (Life admin) replaces admin-boiler.jpg
  'boiler': RyIcon(Color(0xFF8A6512), Color(0xFFF6EACB), [
    'M7.5 2.5h9a2 2 0 0 1 2 2v11.5a2 2 0 0 1 -2 2h-9a2 2 0 0 1 -2 -2v-11.5a2 2 0 0 1 2 -2z',
    'M5.5 7h13',
    'M12 15.3c-1.5 0-2.4-1-2.4-2.2 0-1.5 1.4-2.3 2.4-3.7 1 1.4 2.4 2.2 2.4 3.7 0 1.2-.9 2.2-2.4 2.2z',
    'M9 18v3.5M15 18v3.5',
  ]),
  // Home insurance (Life admin) replaces admin-home-insurance.jpg
  'home-insurance': RyIcon(Color(0xFF8A6512), Color(0xFFF6EACB), [
    'M4 11l8-7 8 7v9a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1z',
    'M12 10.8l3.2 1.2v2.4c0 2-1.4 3.3-3.2 3.8-1.8-.5-3.2-1.8-3.2-3.8V12z',
  ]),
  // Broadband (Life admin) replaces admin-broadband.jpg
  'broadband': RyIcon(Color(0xFF8A6512), Color(0xFFF6EACB), [
    'M2.8 9.2a13.5 13.5 0 0 1 18.4 0',
    'M5.8 12.6a9 9 0 0 1 12.4 0',
    'M8.9 16a4.6 4.6 0 0 1 6.2 0',
    'M12 19.4h.01',
  ]),
  // Mobile contract (Life admin) replaces admin-mobile.jpg
  'mobile': RyIcon(Color(0xFF8A6512), Color(0xFFF6EACB), [
    'M9.0 2.5h6.0a2.5 2.5 0 0 1 2.5 2.5v14.0a2.5 2.5 0 0 1 -2.5 2.5h-6.0a2.5 2.5 0 0 1 -2.5 -2.5v-14.0a2.5 2.5 0 0 1 2.5 -2.5z',
    'M10.5 18.3h3',
  ]),
  // Passport (Life admin) replaces admin-passport.jpg
  'passport': RyIcon(Color(0xFF8A6512), Color(0xFFF6EACB), [
    'M7 2.5h10a2 2 0 0 1 2 2v15a2 2 0 0 1 -2 2h-10a2 2 0 0 1 -2 -2v-15a2 2 0 0 1 2 -2z',
    'M8.4 10.2a3.6 3.6 0 1 0 7.2 0a3.6 3.6 0 1 0 -7.2 0z',
    'M8.4 10.2h7.2',
    'M12 6.6c-1 1-1.4 2.2-1.4 3.6s.4 2.6 1.4 3.6c1-1 1.4-2.2 1.4-3.6S13 7.6 12 6.6z',
    'M9 17.5h6',
  ]),
  // Pet insurance (Life admin) replaces admin-pet-insurance.jpg
  'pet-insurance': RyIcon(Color(0xFF8A6512), Color(0xFFF6EACB), [
    'M4.8999999999999995 10.4a1.7 1.7 0 1 0 3.4 0a1.7 1.7 0 1 0 -3.4 0zM7.8999999999999995 6a1.7 1.7 0 1 0 3.4 0a1.7 1.7 0 1 0 -3.4 0zM12.700000000000001 6a1.7 1.7 0 1 0 3.4 0a1.7 1.7 0 1 0 -3.4 0zM15.7 10.4a1.7 1.7 0 1 0 3.4 0a1.7 1.7 0 1 0 -3.4 0zM12 11.5c-2.6 0-5 3.4-5 5.6 0 1.6 1.2 2.4 2.6 2.4 1 0 1.6-.5 2.4-.5s1.4.5 2.4.5c1.4 0 2.6-.8 2.6-2.4 0-2.2-2.4-5.6-5-5.6z',
  ]),
  // Anything else (Life admin) replaces (fallback)
  'admin-other': RyIcon(Color(0xFF8A6512), Color(0xFFF6EACB), [
    'M5.5 5h13.0a2.5 2.5 0 0 1 2.5 2.5v11.0a2.5 2.5 0 0 1 -2.5 2.5h-13.0a2.5 2.5 0 0 1 -2.5 -2.5v-11.0a2.5 2.5 0 0 1 2.5 -2.5z',
    'M3 10h18M8 3v4M16 3v4',
    'M14.5 13.2a3 3 0 1 0 .4 3',
    'M15 11.8v1.7h-1.7',
  ]),
  // Fruit & veg (Aisles) replaces aisle-fresh.jpg
  'fresh': RyIcon(Color(0xFF235440), Color(0xFFDEF0E1), [
    'M12 21c-4.5 0-7-3.2-7-7.2C5 9 8.3 6.5 12 6.5s7 2.5 7 7.3c0 4-2.5 7.2-7 7.2z',
    'M12 6.5c0-2 1-3.5 3-4',
    'M12 6.5C11 4.8 9.6 4 7.8 4c.3 1.8 2 2.6 4.2 2.5',
  ]),
  // Bakery (Aisles) replaces aisle-bakery.jpg
  'bakery': RyIcon(Color(0xFF76482C), Color(0xFFFFEAD7), [
    'M5 20V11a4 4 0 0 1-1-2.6C4 5.9 7.6 4 12 4s8 1.9 8 4.4a4 4 0 0 1-1 2.6v9z',
    'M9 9.5l1.5 1.5M13 8.5l1.5 1.5',
  ]),
  // Dairy (Aisles) replaces aisle-dairy.jpg
  'dairy': RyIcon(Color(0xFF6E5224), Color(0xFFFFEFCF), [
    'M8 3h8v3l2 3v12H6V9l2-3z',
    'M6 12h12',
    'M8 6h8',
  ]),
  // Meat & fish (Aisles) replaces aisle-meat.jpg
  'meat': RyIcon(Color(0xFF803941), Color(0xFFF9E0E2), [
    'M3 12c3-4.5 9-6 14-2l4-3v10l-4-3c-5 4-11 2.5-14-2z',
    'M8 11.2h.01',
  ]),
  // Frozen (Aisles) replaces aisle-frozen.jpg
  'frozen': RyIcon(Color(0xFF244F72), Color(0xFFDCEEFA), [
    'M12 3v18M4.2 7.5l15.6 9M4.2 16.5l15.6-9M9.5 4.5L12 7l2.5-2.5M9.5 19.5L12 17l2.5 2.5',
  ]),
  // Cupboard (Aisles) replaces aisle-cupboard.jpg
  'cupboard': RyIcon(Color(0xFF6B5A2E), Color(0xFFF3ECD8), [
    'M6 5.5c0-1.4 2.7-2.5 6-2.5s6 1.1 6 2.5v13c0 1.4-2.7 2.5-6 2.5s-6-1.1-6-2.5z',
    'M6 5.5C6 6.9 8.7 8 12 8s6-1.1 6-2.5',
    'M6 10.5c0 1.4 2.7 2.5 6 2.5s6-1.1 6-2.5M6 15c0 1.4 2.7 2.5 6 2.5s6-1.1 6-2.5',
  ]),
  // Drinks (Aisles) replaces aisle-drinks.jpg
  'drinks': RyIcon(Color(0xFF674582), Color(0xFFEEE3F8), [
    'M10 2.5h4v3l1.8 2.7V20a1.5 1.5 0 0 1-1.5 1.5H9.7A1.5 1.5 0 0 1 8.2 20V8.2L10 5.5z',
    'M8.2 12h7.6M8.2 16.5h7.6',
  ]),
  // Beer, wine & spirits (Aisles) replaces aisle-alcohol.jpg
  'alcohol': RyIcon(Color(0xFF723C5A), Color(0xFFF3E2EB), [
    'M7.5 3h9l-.4 4.6a4.1 4.1 0 0 1-8.2 0z',
    'M12 11.7V20.5M8.5 20.5h7M7.8 6.8h8.4',
  ]),
  // Treats & snacks (Aisles) replaces aisle-snacks.jpg
  'snacks': RyIcon(Color(0xFF85492F), Color(0xFFF9E4D7), [
    'M3.5 12a8.5 8.5 0 1 0 17.0 0a8.5 8.5 0 1 0 -17.0 0z',
    'M9 8.8h.01M14.6 8.5h.01M15.3 13.8h.01M9.8 14.6h.01M12.2 11.6h.01',
  ]),
  // World food (Aisles) replaces aisle-world-food.jpg
  'world-food': RyIcon(Color(0xFF454C83), Color(0xFFE4E8FA), [
    'M3.5 12.5h17a8.5 8 0 0 1-17 0z',
    'M9 20.5h6',
    'M13.5 9.5L20 3M10.5 9.5l6.5-5.5',
  ]),
  // Household (Aisles) replaces aisle-household.jpg
  'household': RyIcon(Color(0xFF2F5D55), Color(0xFFDBF0EC), [
    'M8 9h7v12H8z',
    'M10 9V6h3v3M13 6h3',
    'M18.5 4.5h1M18.5 7.5h1M18.5 10.5h1',
  ]),
  // Health & beauty (Aisles) replaces aisle-beauty.jpg
  'beauty': RyIcon(Color(0xFF794766), Color(0xFFF8E2EC), [
    'M8.5 10.5h7V20a1.5 1.5 0 0 1-1.5 1.5h-4A1.5 1.5 0 0 1 8.5 20z',
    'M10.5 10.5V7.5h3v3',
    'M12 7.5V4.5H8.5',
    'M10.5 15h3',
  ]),
  // Baby & toddler (Aisles) replaces aisle-baby.jpg
  'baby': RyIcon(Color(0xFF82562D), Color(0xFFFFEFDA), [
    'M9 9h6v10a2.5 2.5 0 0 1-2.5 2.5h-1A2.5 2.5 0 0 1 9 19z',
    'M8 9h8',
    'M10 9V7.2a2 2 0 0 1 4 0V9',
    'M12 5.2V3.5',
    'M9 13h2M9 16h2',
  ]),
  // Pets (Aisles) replaces aisle-pets.jpg
  'pets': RyIcon(Color(0xFF4F6337), Color(0xFFE6EDDA), [
    'M4.8999999999999995 10.4a1.7 1.7 0 1 0 3.4 0a1.7 1.7 0 1 0 -3.4 0zM7.8999999999999995 6a1.7 1.7 0 1 0 3.4 0a1.7 1.7 0 1 0 -3.4 0zM12.700000000000001 6a1.7 1.7 0 1 0 3.4 0a1.7 1.7 0 1 0 -3.4 0zM15.7 10.4a1.7 1.7 0 1 0 3.4 0a1.7 1.7 0 1 0 -3.4 0zM12 11.5c-2.6 0-5 3.4-5 5.6 0 1.6 1.2 2.4 2.6 2.4 1 0 1.6-.5 2.4-.5s1.4.5 2.4.5c1.4 0 2.6-.8 2.6-2.4 0-2.2-2.4-5.6-5-5.6z',
  ]),
  // Christmas (Occasions) replaces christmas.png, christmas-plan.png
  'christmas': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M12 3l4.2 5.5h-2.4l3.9 5h-2.6l3.9 5.5H5l3.9-5.5H6.3l3.9-5h-2.4z',
    'M12 19v2.5',
  ]),
  // Easter (Occasions) replaces easter.jpg
  'easter': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M12 3c3.6 0 6.5 6 6.5 10.5a6.5 6.5 0 0 1-13 0C5.5 9 8.4 3 12 3z',
    'M5.8 12.2l2.1 1.5 2.1-1.5 2 1.5 2-1.5 2.1 1.5 2.1-1.5',
  ]),
  // Birthday (Occasions) replaces birthday.jpg
  'birthday': RyIcon(Color(0xFFC23E6C), Color(0xFFFADDE8), [
    'M4 21h16v-8H4z',
    'M4 16.5c2 1.4 4 1.4 5.3 0s4-1.4 5.4 0 4 1.4 5.3 0',
    'M12 13V9.5',
    'M12 7.2c-1.1-1 0-2.6 0-3.2 0 .6 1.1 2.2 0 3.2z',
  ]),
  // Anniversary (Occasions) replaces anniversary.jpg
  'anniversary': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M3.8 14.5a5.2 5.2 0 1 0 10.4 0a5.2 5.2 0 1 0 -10.4 0z',
    'M9.8 14.5a5.2 5.2 0 1 0 10.4 0a5.2 5.2 0 1 0 -10.4 0z',
    'M15 3.5l1.8 2.2-1.8 2-1.8-2z',
  ]),
  // Mother's Day (Occasions) replaces mothers-day.jpg
  'mothers-day': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M12 21v-9',
    'M12 12c-2.9 0-5-2.2-5-5.4V4l2.5 2L12 3.5 14.5 6 17 4v2.6c0 3.2-2.1 5.4-5 5.4z',
    'M12 17.5c-2.6 0-4.5-1.4-5-3.5 2.6 0 4.5 1.4 5 3.5zM12 17.5c2.6 0 4.5-1.4 5-3.5-2.6 0-4.5 1.4-5 3.5z',
  ]),
  // Father's Day (Occasions) replaces fathers-day.jpg
  'fathers-day': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M9.8 3h4.4l-.9 3.2h-2.6z',
    'M10.7 6.2L8.5 16.8 12 21l3.5-4.2-2.2-10.6',
  ]),
  // New Year (Occasions) replaces new-year.jpg
  'new-year': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M12 3v4M12 17v4M3 12h4M17 12h4M5.6 5.6l2.8 2.8M15.6 15.6l2.8 2.8M5.6 18.4l2.8-2.8M15.6 8.4l2.8-2.8',
  ]),
  // Valentine's Day (Occasions) replaces valentines.jpg
  'valentines': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M12 20C5.5 15.5 3 12 3 8.6a4.6 4.6 0 0 1 9-1.4 4.6 4.6 0 0 1 9 1.4c0 3.4-2.5 6.9-9 11.4z',
  ]),
  // St Patrick's Day (Occasions) replaces st-patricks.jpg
  'st-patricks': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M12 11.2C9.6 9.6 8.6 8.4 8.6 6.9a1.9 1.9 0 0 1 3.4-1.2 1.9 1.9 0 0 1 3.4 1.2c0 1.5-1 2.7-3.4 4.3z',
    'M11.2 12.2c-1.6 2.4-2.8 3.4-4.3 3.4a1.9 1.9 0 0 1-1.2-3.4A1.9 1.9 0 0 1 6.9 8.8c1.5 0 2.7 1 4.3 3.4z',
    'M12.8 12.2c1.6 2.4 2.8 3.4 4.3 3.4a1.9 1.9 0 0 0 1.2-3.4 1.9 1.9 0 0 0-1.2-3.4c-1.5 0-2.7 1-4.3 3.4z',
    'M12 12.5c.3 3.4 1.3 6.3 3.2 8.5',
  ]),
  // Halloween (Occasions) replaces halloween.jpg
  'halloween': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M12 7.5c-4.5 0-8 2.6-8 6.6S7.5 21 12 21s8-2.9 8-6.9-3.5-6.6-8-6.6z',
    'M12 7.5c-1.9 0-3 3-3 6.8S10.1 21 12 21s3-2.9 3-6.7-1.1-6.8-3-6.8z',
    'M12 7.5V5c0-.9.7-1.6 1.6-1.6',
  ]),
  // Bonfire Night (Occasions) replaces bonfire-night.jpg
  'bonfire-night': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M12 21c-3.9 0-6.5-2.6-6.5-6.2 0-3.9 3.3-5.6 4.4-9.8 2.7 1.8 3.4 4 3 6 1.1-.4 2-1.5 2.4-2.8 2 1.7 3.2 4 3.2 6.6 0 3.6-2.6 6.2-6.5 6.2z',
    'M12 21c-1.5 0-2.5-1-2.5-2.4 0-1.6 1.3-2.4 2.5-4 1.2 1.6 2.5 2.4 2.5 4 0 1.4-1 2.4-2.5 2.4z',
  ]),
  // Thanksgiving (Occasions) replaces thanksgiving.jpg
  'thanksgiving': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M5 19C5 10.5 10 5 20 4c-1 10-6.5 15-15 15z',
    'M5 19c3.5-3.8 7-7.3 10.5-10.5',
  ]),
  // Boxing Day (Occasions) replaces boxing-day.jpg
  'boxing-day': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M3.5 8L12 4l8.5 4v9L12 21l-8.5-4z',
    'M3.5 8l8.5 4 8.5-4M12 12v9',
    'M7.8 6l8.5 4',
  ]),
  // Any other occasion (Occasions) replaces (fallback)
  'occasion-other': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M5.5 5h13.0a2.5 2.5 0 0 1 2.5 2.5v11.0a2.5 2.5 0 0 1 -2.5 2.5h-13.0a2.5 2.5 0 0 1 -2.5 -2.5v-11.0a2.5 2.5 0 0 1 2.5 -2.5z',
    'M3 10h18M8 3v4M16 3v4',
    'M12 12.6l1 2 2.2.3-1.6 1.5.4 2.2-2-1-2 1 .4-2.2-1.6-1.5 2.2-.3z',
  ]),
  // Milestones (Occasions): a mortarboard for graduating.
  'graduation': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M2.5 9.5L12 5l9.5 4.5L12 14z',
    'M6.5 11.6v4.2c0 1.6 2.5 3 5.5 3s5.5-1.4 5.5-3v-4.2',
    'M21.5 9.5v5',
  ]),
  // Milestones (Occasions): a briefcase for a new job.
  'new-job': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M4.5 8h15a1.5 1.5 0 0 1 1.5 1.5v9a1.5 1.5 0 0 1-1.5 1.5h-15A1.5 1.5 0 0 1 3 18.5v-9A1.5 1.5 0 0 1 4.5 8z',
    'M9 8V6a1.5 1.5 0 0 1 1.5-1.5h3A1.5 1.5 0 0 1 15 6v2',
    'M3 13h18',
  ]),
  // Milestones (Occasions): two people for friends.
  'friends': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M6 8a3 3 0 1 0 6 0a3 3 0 1 0 -6 0z',
    'M3.5 19.5c0-3.2 2.5-5.5 5.5-5.5s5.5 2.3 5.5 5.5',
    'M16 11a2.5 2.5 0 1 0 0-5',
    'M17 14.2c2.2.5 3.5 2.6 3.5 5.3',
  ]),
  // Milestones (Occasions): a house for moving in.
  'moved-in': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M4 11l8-6.5 8 6.5',
    'M6 9.5V20h12V9.5',
    'M10 20v-5h4v5',
  ]),
  // Milestones (Occasions): a candle for remembering someone.
  'remembering': RyIcon(Color(0xFF5E6A73), Color(0xFFE6EAED), [
    'M9 21v-9h6v9',
    'M12 9c-1.3-1-1.3-2.8 0-4.5 1.3 1.7 1.3 3.5 0 4.5z',
    'M7 21h10',
  ]),
  // Milestones (Occasions): a flag for any other milestone.
  'milestone': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M6 21V4',
    'M6 4.5h11l-2.5 4 2.5 4H6',
  ]),
  // Occasions (Sections) replaces section-occasions.png
  'section-occasions': RyIcon(Color(0xFFC4553C), Color(0xFFFBE4DC), [
    'M5.5 5h13.0a2.5 2.5 0 0 1 2.5 2.5v11.0a2.5 2.5 0 0 1 -2.5 2.5h-13.0a2.5 2.5 0 0 1 -2.5 -2.5v-11.0a2.5 2.5 0 0 1 2.5 -2.5z',
    'M3 10h18M8 3v4M16 3v4',
    'M12 12.6l1 2 2.2.3-1.6 1.5.4 2.2-2-1-2 1 .4-2.2-1.6-1.5 2.2-.3z',
  ]),
  // Shopping (Sections) replaces section-shopping.png
  'section-shopping': RyIcon(Color(0xFF21786A), Color(0xFFD8EFE9), [
    'M4 10h16l-1.6 9.2a2 2 0 0 1-2 1.8H7.6a2 2 0 0 1-2-1.8z',
    'M8.5 10l3.5-6 3.5 6M9.5 14v3M14.5 14v3',
  ]),
  // Life admin (Sections) replaces section-life-admin.png
  'section-life-admin': RyIcon(Color(0xFF8A6512), Color(0xFFF6EACB), [
    'M3.5 7a2 2 0 0 1 2-2h4l2 2.5h7a2 2 0 0 1 2 2V18a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z',
    'M9 14l2 2 4-4',
  ]),
  // People (Sections) replaces section-people.png
  'section-people': RyIcon(Color(0xFFC23E6C), Color(0xFFFADDE8), [
    'M5.5 8.5a3.5 3.5 0 1 0 7.0 0a3.5 3.5 0 1 0 -7.0 0z',
    'M2.5 20a6.5 6.5 0 0 1 13 0',
    'M15.5 5.2a3.5 3.5 0 0 1 0 6.6M18 14.2a6.5 6.5 0 0 1 3.5 5.8',
  ]),
  // Gifts (Sections) replaces section-gifts.png
  'section-gifts': RyIcon(Color(0xFFC23E6C), Color(0xFFFADDE8), [
    'M4.5 8h15a1 1 0 0 1 1 1v2.5a1 1 0 0 1 -1 1h-15a1 1 0 0 1 -1 -1v-2.5a1 1 0 0 1 1 -1z',
    'M5 12.5V21h14v-8.5M12 8v13',
    'M12 8c-1.5-3.5-5.5-4-5.5-1.5S10 8 12 8zM12 8c1.5-3.5 5.5-4 5.5-1.5S14 8 12 8z',
  ]),
  // Recommendations (Sections) replaces section-recommendations.png
  'section-recommendations': RyIcon(Color(0xFF2F4BB8), Color(0xFFE3E8FA), [
    'M12 3.5l2.6 5.3 5.8.8-4.2 4.1 1 5.8-5.2-2.7-5.2 2.7 1-5.8-4.2-4.1 5.8-.8z',
  ]),
  // Household (Sections) replaces section-household.png
  'section-household': RyIcon(Color(0xFF21786A), Color(0xFFD8EFE9), [
    'M4 11l8-7 8 7v9a1 1 0 0 1-1 1h-4.5v-6h-5v6H5a1 1 0 0 1-1-1z',
  ]),
};

/// Draws one icon from the set on its tinted rounded square. Everyday icons are
/// painted. Birthdays and occasions are too, while Festive cards is on.
class RyIconTile extends StatelessWidget {
  const RyIconTile(this.name, {super.key, this.size = 40})
    : ink = null,
      tint = null,
      _line = false,
      _plain = false;

  /// Always the line drawing, such as when remembering someone.
  const RyIconTile.line(this.name, {super.key, this.size = 40})
    : ink = null,
      tint = null,
      _line = true,
      _plain = false;

  /// Paints [ink] and [tint] exactly as given, instead of matching them to
  /// the theme. For a tile that sits on a coloured card.
  const RyIconTile.plain(
    this.name, {
    super.key,
    this.size = 40,
    required Color this.ink,
    required Color this.tint,
  }) : _line = true,
       _plain = true;

  /// A key from [ryIcons]. Unknown keys draw an empty tile.
  final String name;
  final double size;
  final Color? ink;
  final Color? tint;
  final bool _line;
  final bool _plain;

  @override
  Widget build(BuildContext context) {
    if (_line) return _drawLine();
    if (PaintedTile.has(name)) return PaintedTile(name, size: size);
    final look = FestiveLook.named(name);
    if (look?.icon == null) return _drawLine();
    return ValueListenableBuilder(
      valueListenable: festiveCards,
      builder: (context, festive, _) => festive
          ? FestiveIconTile(
              look!.icon!,
              tint: look.tint,
              size: size,
              still: true,
            )
          : _drawLine(),
    );
  }

  Widget _drawLine() {
    final icon = ryIcons[name];
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: _plain
              ? tint
              : washFor(tint ?? icon?.tint ?? const Color(0xffefece4)),
          borderRadius: BorderRadius.circular(size * .3),
        ),
        alignment: Alignment.center,
        child: icon == null
            ? null
            : CustomPaint(
                size: Size.square(size * .55),
                painter: RyIconPainter(
                  icon.paths,
                  _plain ? ink! : inkFor(ink ?? icon.ink),
                ),
              ),
      ),
    );
  }
}

/// Paints icon paths drawn on a 24 by 24 grid, scaled to the canvas.
class RyIconPainter extends CustomPainter {
  RyIconPainter(this.paths, this.colour);

  final List<String> paths;
  final Color colour;

  static final _cache = <String, Path>{};

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24;
    canvas.scale(scale);
    final paint = Paint()
      ..color = colour
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final data in paths) {
      canvas.drawPath(_cache[data] ??= parseSvgPathData(data), paint);
    }
  }

  @override
  bool shouldRepaint(RyIconPainter oldDelegate) =>
      oldDelegate.colour != colour || oldDelegate.paths != paths;
}
