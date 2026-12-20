import 'occasion_art.dart';

({String label, List<String> tasks})? starterChecklistFor(OccasionArt art) =>
    switch (art) {
      OccasionArt.christmas => (
        label: 'Christmas',
        tasks: const [
          'Get the Christmas tree down from storage',
          'Put up the tree and decorations',
          'Confirm who’s coming for Christmas',
          'Plan the Christmas menu',
          'Send Christmas cards',
          'Do the Christmas food shop',
          'Wrap presents',
          'Take down the tree and pack away decorations',
        ],
      ),
      OccasionArt.easter => (
        label: 'Easter',
        tasks: const [
          'Get Easter eggs or treats',
          'Plan the Easter meal',
          'Organise an egg hunt',
          'Confirm Easter weekend plans',
        ],
      ),
      OccasionArt.birthday => (
        label: 'birthday',
        tasks: const [
          'Choose a card',
          'Plan the birthday celebration',
          'Invite guests',
          'Order or bake a birthday cake',
          'Get candles and decorations',
        ],
      ),
      OccasionArt.anniversary => (
        label: 'anniversary',
        tasks: const [
          'Choose a way to celebrate',
          'Book a table or plan a meal at home',
          'Write an anniversary card',
          'Pick a photo or memory to share',
        ],
      ),
      OccasionArt.mothersDay => (
        label: 'Mother’s Day',
        tasks: const [
          'Get or make a Mother’s Day card',
          'Arrange a visit or call',
          'Choose flowers or a treat',
          'Book lunch or plan a meal at home',
        ],
      ),
      OccasionArt.fathersDay => (
        label: 'Father’s Day',
        tasks: const [
          'Get or make a Father’s Day card',
          'Arrange a visit or call',
          'Plan an activity together',
          'Pick up his favourite food or drink',
        ],
      ),
      OccasionArt.newYear => (
        label: 'New Year’s Day',
        tasks: const [
          'Confirm plans for the New Year',
          'Get snacks and drinks',
          'Plan a New Year’s Day brunch or walk',
          'Send New Year wishes',
        ],
      ),
      OccasionArt.valentines => (
        label: 'Valentine’s Day',
        tasks: const [
          'Write a Valentine’s card',
          'Book a table or plan a meal at home',
          'Pick up flowers or chocolates',
          'Set aside time together',
        ],
      ),
      OccasionArt.stPatricks => (
        label: 'St Patrick’s Day',
        tasks: const [
          'Check local parade or event times',
          'Find something green to wear',
          'Plan food and drinks',
          'Confirm who’s joining',
        ],
      ),
      OccasionArt.halloween => (
        label: 'Halloween',
        tasks: const [
          'Get sweets for trick-or-treaters',
          'Choose or finish costumes',
          'Get a pumpkin for carving',
          'Put up Halloween decorations',
          'Plan the evening or trick-or-treat route',
        ],
      ),
      OccasionArt.bonfireNight => (
        label: 'Bonfire Night',
        tasks: const [
          'Find a local fireworks display',
          'Book tickets if needed',
          'Plan travel and a meeting place',
          'Get warm clothes and a hot drink',
        ],
      ),
      OccasionArt.thanksgiving => (
        label: 'Thanksgiving',
        tasks: const [
          'Confirm who’s coming',
          'Plan the Thanksgiving menu',
          'Agree who’s bringing each dish',
          'Shop for ingredients',
          'Set the table',
        ],
      ),
      OccasionArt.boxingDay => (
        label: 'Boxing Day',
        tasks: const [
          'Confirm visits or travel plans',
          'Plan a meal with Christmas leftovers',
          'Pick a walk, game or film',
          'Check opening times for any outings',
        ],
      ),
      OccasionArt.custom => null,
      OccasionArt.graduated => (
        label: 'graduation',
        tasks: const ['Send a message or card', 'Share a photo from the day'],
      ),
      OccasionArt.newJob => (
        label: 'work anniversary',
        tasks: const ['Send a message to say well done'],
      ),
      OccasionArt.married => (
        label: 'anniversary',
        tasks: const [
          'Write an anniversary card',
          'Choose a way to celebrate',
          'Book a table or plan a meal at home',
        ],
      ),
      OccasionArt.together => (
        label: 'anniversary',
        tasks: const [
          'Write a card',
          'Choose a way to celebrate',
          'Pick a photo or memory to share',
        ],
      ),
      OccasionArt.friends => (
        label: 'friendship',
        tasks: const ['Send a message', 'Suggest a catch-up'],
      ),
      OccasionArt.movedIn => (
        label: 'home anniversary',
        tasks: const ['Send a message', 'Plan something at home'],
      ),
      OccasionArt.pet => (
        label: 'pet anniversary',
        tasks: const ['Get a treat or new toy', 'Share a photo'],
      ),
      OccasionArt.passedTest => (
        label: 'driving test',
        tasks: const ['Send a message'],
      ),
      OccasionArt.remembering => (
        label: 'remembering',
        tasks: const [
          'Message or call to check in',
          'Offer to spend time together',
        ],
      ),
      OccasionArt.milestone => null,
    };
