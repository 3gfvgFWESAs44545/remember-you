/// The painted icons people can pick for a shopping aisle, in groups, with the
/// words that find each one. A new icon is drawn in tool/aisle_drawings.py.
typedef AisleIcon = ({String key, String label, String words});

const aisleIconGroups = <({String title, List<AisleIcon> icons})>[
  (
    title: 'Fruit, veg and fresh food',
    icons: [
      (
        key: 'fresh',
        label: 'Fruit and veg',
        words:
            'fruit veg vegetable fresh produce apple greengrocer salad orange pear grape',
      ),
      (key: 'carrot', label: 'Carrots', words: 'carrot root veg parsnip'),
      (
        key: 'broccoli',
        label: 'Greens',
        words: 'broccoli green cabbage kale spinach lettuce salad cauliflower',
      ),
      (key: 'potato', label: 'Potatoes', words: 'potato spud chip mash'),
      (key: 'mushroom', label: 'Mushrooms', words: 'mushroom fungi'),
      (key: 'banana', label: 'Bananas', words: 'banana tropical'),
      (
        key: 'strawberry',
        label: 'Berries',
        words: 'strawberry berry raspberry blueberry cherry',
      ),
      (key: 'tomato', label: 'Tomatoes', words: 'tomato'),
      (key: 'avocado', label: 'Avocados', words: 'avocado'),
      (key: 'corn', label: 'Sweetcorn', words: 'corn sweetcorn maize'),
      (
        key: 'vegan',
        label: 'Vegan',
        words:
            'vegan vegetarian veggie plant based free from tofu gluten organic',
      ),
      (
        key: 'meat',
        label: 'Fish',
        words: 'meat fish seafood salmon tuna fishmonger prawn',
      ),
      (
        key: 'steak',
        label: 'Steak',
        words: 'steak beef butcher lamb pork joint red meat',
      ),
      (
        key: 'chicken',
        label: 'Chicken',
        words: 'chicken poultry turkey roast wings drumstick',
      ),
      (
        key: 'sausages',
        label: 'Sausages',
        words: 'sausage bacon ham hot dog deli gammon salami cold cut',
      ),
      (key: 'eggs', label: 'Eggs', words: 'egg'),
      (key: 'dairy', label: 'Milk', words: 'dairy milk cream oat milk'),
      (key: 'cheese', label: 'Cheese', words: 'cheese cheddar'),
      (key: 'butter', label: 'Butter', words: 'butter spread margarine marg'),
      (
        key: 'yoghurt',
        label: 'Yoghurt',
        words: 'yoghurt yogurt dessert pudding chilled custard',
      ),
    ],
  ),
  (
    title: 'Bakery and meals',
    icons: [
      (
        key: 'bakery',
        label: 'Bread',
        words: 'bakery bread loaf toast roll bagel wrap',
      ),
      (
        key: 'croissant',
        label: 'Pastries',
        words: 'croissant pastry breakfast brunch',
      ),
      (key: 'cakes', label: 'Cake', words: 'cake birthday cake gateau'),
      (key: 'cupcake', label: 'Cupcakes', words: 'cupcake muffin bun'),
      (key: 'pizza', label: 'Pizza', words: 'pizza takeaway italian'),
      (key: 'burger', label: 'Burgers', words: 'burger fast food bun'),
      (
        key: 'sandwich',
        label: 'Sandwiches',
        words: 'sandwich lunch food to go meal deal',
      ),
      (key: 'sushi', label: 'Sushi', words: 'sushi japanese asian chinese'),
      (key: 'taco', label: 'Tacos', words: 'taco mexican tortilla fajita'),
      (
        key: 'lunchbox',
        label: 'Lunchbox',
        words: 'lunchbox packed lunch school lunch ready meal',
      ),
      (key: 'soup', label: 'Soup', words: 'soup stew broth hot meal'),
    ],
  ),
  (
    title: 'Cupboard',
    icons: [
      (
        key: 'cupboard',
        label: 'Tins and jars',
        words: 'cupboard tin can jar pantry store bean tinned canned larder',
      ),
      (key: 'pasta', label: 'Pasta', words: 'pasta spaghetti noodle'),
      (key: 'rice', label: 'Rice', words: 'rice grain couscous pulse lentil'),
      (key: 'cereal', label: 'Cereal', words: 'cereal porridge oat granola'),
      (
        key: 'jam',
        label: 'Jam',
        words: 'jam marmalade preserve spread peanut butter',
      ),
      (key: 'honey', label: 'Honey', words: 'honey syrup'),
      (
        key: 'oil',
        label: 'Oils and sauces',
        words: 'oil vinegar sauce ketchup dressing condiment mayo gravy',
      ),
      (
        key: 'chilli',
        label: 'Chilli',
        words: 'chilli hot spicy pepper curry indian',
      ),
      (
        key: 'spices',
        label: 'Herbs and spices',
        words: 'spice herb seasoning salt',
      ),
      (key: 'baking', label: 'Baking', words: 'baking flour bake sugar'),
      (key: 'nuts', label: 'Nuts', words: 'nut seed dried fruit almond'),
      (
        key: 'wheat',
        label: 'Whole foods',
        words: 'wheat wholefood health food grain bulk',
      ),
      (key: 'pickles', label: 'Pickles', words: 'pickle gherkin olive chutney'),
      (key: 'world-food', label: 'World food', words: 'world international'),
    ],
  ),
  (
    title: 'Treats and frozen',
    icons: [
      (key: 'snacks', label: 'Biscuits', words: 'snack biscuit cookie treat'),
      (key: 'crisps', label: 'Crisps', words: 'crisp popcorn nibble'),
      (key: 'chocolate', label: 'Chocolate', words: 'chocolate choc'),
      (key: 'sweets', label: 'Sweets', words: 'sweet candy lolly pick mix'),
      (
        key: 'ice-cream',
        label: 'Ice cream',
        words: 'ice cream ice lolly gelato sorbet',
      ),
      (key: 'frozen', label: 'Frozen', words: 'frozen freezer ice cold'),
      (
        key: 'snowflake',
        label: 'Snowflake',
        words: 'snowflake winter cold ice',
      ),
    ],
  ),
  (
    title: 'Drinks',
    icons: [
      (
        key: 'drinks',
        label: 'Juice',
        words: 'drink juice squash soft drink smoothie',
      ),
      (key: 'coffee', label: 'Coffee', words: 'coffee cafe espresso hot drink'),
      (key: 'tea', label: 'Tea', words: 'tea herbal cuppa'),
      (key: 'water', label: 'Water', words: 'water bottled'),
      (
        key: 'fizzy-drink',
        label: 'Fizzy drinks',
        words: 'fizzy cola pop soda lemonade energy drink',
      ),
      (
        key: 'alcohol',
        label: 'Wine',
        words: 'alcohol wine spirit off licence prosecco gin',
      ),
      (key: 'beer', label: 'Beer', words: 'beer lager cider ale'),
      (key: 'cocktail', label: 'Cocktails', words: 'cocktail mixer bar'),
    ],
  ),
  (
    title: 'Around the house',
    icons: [
      (key: 'household', label: 'Household', words: 'household spray polish'),
      (
        key: 'cleaning',
        label: 'Cleaning',
        words: 'cleaning mop bucket clean bleach',
      ),
      (
        key: 'laundry',
        label: 'Laundry',
        words: 'laundry washing powder detergent softener',
      ),
      (
        key: 'washing-up',
        label: 'Washing up',
        words: 'washing up dish sponge dishwasher',
      ),
      (
        key: 'loo-roll',
        label: 'Loo roll',
        words: 'loo toilet paper tissue kitchen roll bathroom',
      ),
      (
        key: 'bin',
        label: 'Bins',
        words: 'bin bag rubbish waste recycling foil',
      ),
      (key: 'batteries', label: 'Batteries', words: 'battery charger power'),
      (key: 'gift-idea', label: 'Light bulbs', words: 'light bulb idea'),
      (key: 'candle', label: 'Candles', words: 'candle scent home fragrance'),
      (
        key: 'tools',
        label: 'Tools',
        words: 'tool diy hardware screw fix builder',
      ),
      (key: 'paint', label: 'Paint', words: 'paint decorating wallpaper'),
      (
        key: 'plants',
        label: 'Plants',
        words: 'plant garden gardening outdoor seed compost',
      ),
      (key: 'flowers', label: 'Flowers', words: 'flower florist bouquet'),
      (key: 'bbq', label: 'Barbecue', words: 'bbq barbecue grill charcoal'),
      (
        key: 'kitchen',
        label: 'Kitchen',
        words: 'kitchen pan cook cookware utensil',
      ),
      (
        key: 'homeware',
        label: 'Homeware',
        words: 'homeware furniture lamp lighting sofa',
      ),
      (key: 'storage', label: 'Boxes', words: 'storage box container moving'),
      (
        key: 'bedding',
        label: 'Bedding',
        words: 'bedding bed pillow bedroom sleep towel',
      ),
      (key: 'home-insurance', label: 'Home', words: 'home house'),
    ],
  ),
  (
    title: 'Health and family',
    icons: [
      (
        key: 'beauty',
        label: 'Toiletries',
        words: 'beauty toiletry shampoo soap shower bath skincare',
      ),
      (
        key: 'toothbrush',
        label: 'Teeth',
        words: 'tooth toothbrush toothpaste dental',
      ),
      (
        key: 'medicine',
        label: 'Medicine',
        words:
            'medicine pharmacy chemist tablet vitamin prescription painkiller',
      ),
      (
        key: 'vape',
        label: 'Vapes',
        words: 'vape vaping smoking cigarette tobacco',
      ),
      (key: 'first-aid', label: 'First aid', words: 'first aid health medical'),
      (key: 'plasters', label: 'Plasters', words: 'plaster bandage'),
      (
        key: 'makeup',
        label: 'Make-up',
        words: 'makeup make up cosmetic lipstick nail',
      ),
      (key: 'razor', label: 'Shaving', words: 'razor shaving shave men beard'),
      (
        key: 'hair',
        label: 'Hair',
        words: 'hair hairdresser brush comb conditioner',
      ),
      (
        key: 'perfume',
        label: 'Perfume',
        words: 'perfume aftershave fragrance deodorant',
      ),
      (
        key: 'sun-cream',
        label: 'Sun cream',
        words: 'sun cream suncream sunscreen',
      ),
      (
        key: 'glasses',
        label: 'Glasses',
        words: 'glasses optician contact lens eye',
      ),
      (key: 'baby', label: 'Baby', words: 'baby toddler infant newborn'),
      (
        key: 'baby-bottle',
        label: 'Baby bottle',
        words: 'baby bottle formula feeding',
      ),
      (key: 'nappies', label: 'Nappies', words: 'nappy wipe'),
      (
        key: 'teddy',
        label: 'Toys',
        words: 'toy teddy kid child children nursery',
      ),
      (
        key: 'graduation',
        label: 'School',
        words: 'school university college uniform',
      ),
    ],
  ),
  (
    title: 'Pets',
    icons: [
      (key: 'pets', label: 'Pets', words: 'pet paw'),
      (key: 'pet-insurance', label: 'Dog', words: 'dog puppy'),
      (key: 'cat', label: 'Cat', words: 'cat kitten litter'),
      (
        key: 'rabbit',
        label: 'Rabbit',
        words: 'rabbit bunny guinea pig small pet',
      ),
      (
        key: 'hamster',
        label: 'Hamster',
        words: 'hamster gerbil mouse small pet',
      ),
      (key: 'horse', label: 'Horse', words: 'horse pony stable riding'),
      (key: 'bird', label: 'Birds', words: 'bird budgie chicken feed'),
      (
        key: 'fish-tank',
        label: 'Fish tank',
        words: 'fish tank aquarium goldfish',
      ),
    ],
  ),
  (
    title: 'Clothes, hobbies and more',
    icons: [
      (
        key: 'clothes',
        label: 'Clothes',
        words: 'clothes clothing fashion shirt wear',
      ),
      (key: 'shoes', label: 'Shoes', words: 'shoe trainer boot'),
      (key: 'handbag', label: 'Bags', words: 'handbag purse bag accessory'),
      (
        key: 'jewellery',
        label: 'Jewellery',
        words: 'jewellery ring necklace diamond',
      ),
      (key: 'watch', label: 'Watches', words: 'watch clock'),
      (
        key: 'stationery',
        label: 'Stationery',
        words: 'stationery pen pencil office',
      ),
      (key: 'books', label: 'Books', words: 'book reading'),
      (key: 'new-job', label: 'Work', words: 'work business briefcase'),
      (
        key: 'newspapers',
        label: 'Newspapers',
        words: 'newspaper magazine newsagent',
      ),
      (key: 'post', label: 'Post', words: 'post parcel card stamp envelope'),
      (key: 'games', label: 'Games', words: 'game gaming console'),
      (
        key: 'electronics',
        label: 'Electronics',
        words: 'electronic electrical tv tech gadget computer',
      ),
      (key: 'mobile', label: 'Phones', words: 'phone mobile sim'),
      (key: 'music', label: 'Music', words: 'music audio'),
      (key: 'sports', label: 'Sports', words: 'sport football gym fitness'),
      (key: 'bikes', label: 'Bikes', words: 'bike cycling bicycle'),
      (key: 'swimming', label: 'Swimming', words: 'swimming swim pool goggle'),
      (key: 'fishing', label: 'Fishing', words: 'fishing angling bait'),
      (
        key: 'car-insurance',
        label: 'Car',
        words: 'car motor garage petrol fuel',
      ),
      (
        key: 'crafts',
        label: 'Crafts',
        words: 'craft knitting sewing wool haberdashery art',
      ),
      (key: 'camping', label: 'Camping', words: 'camping tent hiking'),
    ],
  ),
  (
    title: 'Occasions and trips',
    icons: [
      (key: 'party', label: 'Party', words: 'party balloon celebration'),
      (key: 'church', label: 'Church', words: 'church faith wedding charity'),
      (
        key: 'section-gifts',
        label: 'Gifts',
        words: 'gift present wrap wrapping',
      ),
      (
        key: 'seasonal-christmas',
        label: 'Christmas',
        words: 'christmas xmas festive advent',
      ),
      (key: 'seasonal-easter', label: 'Easter', words: 'easter'),
      (
        key: 'seasonal-halloween',
        label: 'Halloween',
        words: 'halloween pumpkin',
      ),
      (key: 'summer', label: 'Summer', words: 'summer seasonal beach sunny'),
      (
        key: 'travel',
        label: 'Travel',
        words: 'travel holiday suitcase luggage',
      ),
      (key: 'rainy-day', label: 'Rainy day', words: 'rain umbrella weather'),
    ],
  ),
  (
    title: 'Shops and everything else',
    icons: [
      (
        key: 'aisle-other',
        label: 'Basket tag',
        words: 'other misc miscellaneous everything else',
      ),
      (
        key: 'trolley',
        label: 'Trolley',
        words: 'trolley big shop supermarket weekly shop',
      ),
      (
        key: 'local-shop',
        label: 'Local shop',
        words: 'local shop corner shop market farm shop',
      ),
      (
        key: 'quick-stop',
        label: 'Quick stop',
        words: 'quick on the way top up essential',
      ),
      (key: 'money', label: 'Money', words: 'money cash bank budget'),
      (
        key: 'receipt',
        label: 'Bills and receipts',
        words: 'bill receipt voucher coupon',
      ),
      (key: 'keys', label: 'Keys', words: 'key locksmith rent'),
      (
        key: 'offers',
        label: 'Offers',
        words: 'offer sale deal reduced bargain discount middle aisle',
      ),
      (key: 'favourites', label: 'Favourites', words: 'favourite usual love'),
      (key: 'star', label: 'Star', words: 'star special best'),
    ],
  ),
];

/// Every icon, in the order they're shown.
final aisleIcons = [for (final group in aisleIconGroups) ...group.icons];

/// "Batteries & Bulbs" becomes [battery, bulb], so plurals still match.
List<String> _words(String text) => [
  for (final word in text.toLowerCase().split(RegExp(r'[^a-z0-9]+')))
    if (word.isNotEmpty) _singular(word),
];

String _singular(String word) {
  if (word.length < 4 || word.endsWith('ss')) return word;
  if (word.endsWith('ies')) return '${word.substring(0, word.length - 3)}y';
  if (RegExp(r'(o|ch|sh|x)es$').hasMatch(word)) {
    return word.substring(0, word.length - 2);
  }
  return word.endsWith('s') ? word.substring(0, word.length - 1) : word;
}

/// The icons matching what someone typed. Each word they type has to start one
/// of the icon's own words.
List<AisleIcon> searchAisleIcons(String query) {
  final wanted = _words(query);
  if (wanted.isEmpty) return aisleIcons;
  return [
    for (final icon in aisleIcons)
      if (_words('${icon.label} ${icon.words}') case final words
          when wanted.every(
            (want) => words.any((word) => word.startsWith(want)),
          ))
        icon,
  ];
}

/// The icon that best fits an aisle's name, such as the dog for "Dog food", or
/// null when nothing does. More matching words win, then the longest one, then
/// the icon whose own name it is.
String? suggestAisleIcon(String name) {
  final all = _words(name).where((word) => word.length > 2).toSet();
  // "Dog food" is about the dog.
  final telling = all.difference(const {'food', 'aisle', 'shop', 'the', 'and'});
  final wanted = telling.isEmpty ? all : telling;
  String? best;
  var bestScore = 0;
  for (final icon in aisleIcons) {
    final label = _words(icon.label).toSet();
    final matches = wanted.intersection({...label, ..._words(icon.words)});
    if (matches.isEmpty) continue;
    final longest = matches.fold(
      0,
      (length, word) => word.length > length ? word.length : length,
    );
    final score =
        matches.length * 1000 +
        longest * 10 +
        (matches.any(label.contains) ? 5 : 0);
    if (score > bestScore) {
      best = icon.key;
      bestScore = score;
    }
  }
  return best;
}
