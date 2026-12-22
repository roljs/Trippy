/// The drawings a trip can have as its picture.
enum TripScene {
  oldtown,
  skyline,
  coast,
  mountains,
  desert,

  /// For places that are not known.
  road;

  /// The scene of the first place in [destination] that is known.
  static TripScene forDestination(String destination) {
    final text = ' ${_plain(destination)} ';
    TripScene? found;
    var first = text.length;
    for (final MapEntry(key: scene, value: places) in _places.entries) {
      for (final place in places) {
        final at = text.indexOf(' $place ');
        if (at >= 0 && at < first) {
          first = at;
          found = scene;
        }
      }
    }
    return found ?? road;
  }

  static String _plain(String text) {
    const accents = {
      'a': 'áàâãäåā',
      'e': 'éèêëē',
      'i': 'íìîïī',
      'o': 'óòôõöøō',
      'u': 'úùûüū',
      'c': 'ç',
      'n': 'ñ',
    };
    var plain = text.toLowerCase();
    for (final MapEntry(key: letter, value: variants) in accents.entries) {
      plain = plain.replaceAll(RegExp('[$variants]'), letter);
    }
    return plain.replaceAll(RegExp('[^a-z0-9]+'), ' ').trim();
  }

  static const _places = <TripScene, List<String>>{
    oldtown: [
      'lisbon', 'lisboa', 'porto', 'sintra', 'portugal', 'spain', 'espana',
      'madrid', 'seville', 'sevilla', 'granada', 'toledo', 'italy', 'italia',
      'rome', 'roma', 'florence', 'firenze', 'venice', 'venezia', 'siena',
      'tuscany', 'bologna', 'verona', 'france', 'paris', 'lyon', 'strasbourg',
      'bordeaux', 'prague', 'praha', 'czechia', 'czech republic', 'vienna',
      'wien', 'budapest', 'hungary', 'krakow', 'warsaw', 'poland', 'germany',
      'berlin', 'munich', 'heidelberg', 'england', 'united kingdom', 'uk',
      'london', 'edinburgh', 'scotland', 'bath', 'oxford', 'dublin',
      'ireland', 'belgium', 'bruges', 'brussels', 'amsterdam', 'netherlands',
      'copenhagen', 'denmark', 'stockholm', 'sweden', 'tallinn', 'estonia',
      'riga', 'greece', 'athens', 'istanbul', 'turkey', 'turkiye', 'kyoto',
      'nara', 'hanoi', 'hoi an', 'vietnam', 'siem reap', 'angkor', 'cambodia',
      'chiang mai', 'cusco', 'quito', 'antigua', 'guatemala', 'oaxaca',
      'san miguel de allende', 'guanajuato', 'puebla', 'havana', 'cuba',
      'luang prabang', 'laos', 'quebec', 'europe',
    ],
    skyline: [
      'new york', 'nyc', 'manhattan', 'chicago', 'boston', 'philadelphia',
      'washington', 'seattle', 'san francisco', 'los angeles', 'houston',
      'dallas', 'atlanta', 'toronto', 'montreal', 'vancouver', 'mexico city',
      'ciudad de mexico', 'cdmx', 'monterrey', 'guadalajara', 'bogota',
      'medellin', 'santiago', 'buenos aires', 'sao paulo', 'tokyo', 'osaka',
      'yokohama', 'japan', 'seoul', 'busan', 'south korea', 'korea',
      'shanghai', 'beijing', 'china', 'hong kong', 'taipei', 'taiwan',
      'singapore', 'singapur', 'kuala lumpur', 'malaysia', 'bangkok',
      'ho chi minh city', 'saigon', 'mumbai', 'delhi', 'india', 'sydney',
      'melbourne', 'frankfurt', 'milan', 'milano', 'rotterdam', 'tel aviv',
    ],
    coast: [
      'miami', 'florida', 'key west', 'hawaii', 'honolulu', 'maui', 'cancun',
      'tulum', 'playa del carmen', 'cozumel', 'puerto vallarta', 'los cabos',
      'cabo', 'caribbean', 'bahamas', 'jamaica', 'aruba', 'barbados',
      'puerto rico', 'san juan', 'dominican republic', 'punta cana',
      'costa rica', 'belize', 'cartagena', 'brazil', 'rio de janeiro',
      'thailand', 'tailandia', 'thailandia', 'phuket', 'krabi', 'koh samui',
      'ko samui', 'bali', 'lombok', 'indonesia', 'philippines', 'maldives',
      'sri lanka', 'ha long bay', 'ha long', 'da nang', 'okinawa', 'fiji',
      'tahiti', 'bora bora', 'mauritius', 'seychelles', 'zanzibar',
      'barcelona', 'valencia', 'malaga', 'mallorca', 'ibiza', 'algarve',
      'madeira', 'azores', 'nice', 'cannes', 'riviera', 'amalfi',
      'amalfi coast', 'naples', 'napoli', 'capri', 'sicily', 'sardinia',
      'cinque terre', 'santorini', 'mykonos', 'crete', 'croatia',
      'dubrovnik', 'split', 'malta', 'cyprus', 'san diego', 'cape town',
    ],
    mountains: [
      'switzerland', 'zurich', 'zermatt', 'interlaken', 'geneva', 'austria',
      'innsbruck', 'salzburg', 'dolomites', 'alps', 'chamonix', 'andorra',
      'pyrenees', 'norway', 'oslo', 'bergen', 'tromso', 'iceland',
      'reykjavik', 'patagonia', 'bariloche', 'andes', 'machu picchu', 'peru',
      'nepal', 'kathmandu', 'himalaya', 'bhutan', 'hokkaido', 'sapporo',
      'japanese alps', 'colorado', 'denver', 'aspen', 'vail', 'utah',
      'salt lake city', 'park city', 'yellowstone', 'yosemite',
      'grand teton', 'jackson hole', 'montana', 'wyoming', 'alaska', 'banff',
      'jasper', 'whistler', 'canadian rockies', 'rockies', 'lake tahoe',
      'new zealand', 'queenstown', 'slovenia', 'bled', 'chile', 'finland',
      'lapland',
    ],
    desert: [
      'egypt', 'cairo', 'luxor', 'aswan', 'morocco', 'marrakech', 'marrakesh',
      'fes', 'sahara', 'tunisia', 'jordan', 'petra', 'amman', 'wadi rum',
      'dubai', 'abu dhabi', 'united arab emirates', 'uae', 'oman', 'muscat',
      'qatar', 'doha', 'saudi arabia', 'riyadh', 'israel', 'jerusalem',
      'namibia', 'arizona', 'phoenix', 'sedona', 'grand canyon', 'las vegas',
      'nevada', 'new mexico', 'santa fe', 'death valley', 'joshua tree',
      'palm springs', 'atacama', 'uluru', 'rajasthan', 'jaipur',
    ],
  };
}
