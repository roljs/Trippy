/// Cities that people travel to, with their airports, so that they can be
/// named and found on the map without asking a service.
class WorldCity {
  final String name;
  final List<String> airports;
  final double lat;
  final double lng;

  const WorldCity(this.name, this.airports, this.lat, this.lng);

  static final List<WorldCity> all = [
    for (final line in _cities.trim().split('\n'))
      if (line.split('|') case [final names, final codes, final lat, final lng])
        for (final name in names.split('/'))
          WorldCity(name, codes.isEmpty ? const [] : codes.split(' '),
              double.parse(lat), double.parse(lng)),
  ];

  static final Map<String, WorldCity> _byName = {
    for (final city in all.reversed) city.name.toLowerCase(): city,
  };
  static final Map<String, WorldCity> _byCode = {
    for (final city in all.reversed)
      for (final code in city.airports) code: city,
  };

  static WorldCity? byName(String name) => _byName[name.trim().toLowerCase()];

  /// [code] in capitals, such as LIS
  static WorldCity? byAirport(String code) => _byCode[code.trim()];
}

// name/other name|airports|latitude|longitude
const _cities = '''
Lisbon/Lisboa|LIS|38.72|-9.14
Porto/Oporto|OPO|41.15|-8.61
Sintra||38.80|-9.39
Cascais||38.70|-9.42
Lagos||37.10|-8.67
Faro|FAO|37.02|-7.93
Coimbra||40.21|-8.43
Évora/Evora||38.57|-7.91
Funchal|FNC|32.65|-16.91
Ponta Delgada|PDL|37.74|-25.67
Madrid|MAD|40.42|-3.70
Barcelona|BCN|41.39|2.17
Seville/Sevilla|SVQ|37.39|-5.98
Granada|GRX|37.18|-3.60
Córdoba/Cordoba||37.89|-4.78
Málaga/Malaga|AGP|36.72|-4.42
Valencia|VLC|39.47|-0.38
Bilbao|BIO|43.26|-2.93
San Sebastián/San Sebastian|EAS|43.32|-1.98
Toledo||39.86|-4.03
Palma/Palma de Mallorca|PMI|39.57|2.65
Ibiza|IBZ|38.91|1.43
Tenerife|TFS TFN|28.29|-16.63
Las Palmas|LPA|28.12|-15.43
Santiago de Compostela|SCQ|42.88|-8.54
Paris|CDG ORY BVA|48.86|2.35
Nice|NCE|43.71|7.26
Lyon|LYS|45.76|4.84
Marseille|MRS|43.30|5.37
Bordeaux|BOD|44.84|-0.58
Toulouse|TLS|43.60|1.44
Strasbourg|SXB|48.57|7.75
Avignon||43.95|4.81
Monaco||43.74|7.42
London|LHR LGW STN LTN LCY|51.51|-0.13
Edinburgh|EDI|55.95|-3.19
Glasgow|GLA|55.86|-4.25
Manchester|MAN|53.48|-2.24
Liverpool|LPL|53.41|-2.98
Birmingham|BHX|52.49|-1.89
Bristol|BRS|51.45|-2.59
Bath||51.38|-2.36
Oxford||51.75|-1.26
Cambridge||52.21|0.12
York||53.96|-1.08
Belfast|BFS BHD|54.60|-5.93
Dublin|DUB|53.35|-6.26
Galway||53.27|-9.06
Cork|ORK|51.90|-8.47
Reykjavik/Reykjavík|KEF RKV|64.15|-21.94
Amsterdam|AMS|52.37|4.90
Rotterdam|RTM|51.92|4.48
Brussels|BRU CRL|50.85|4.35
Bruges||51.21|3.22
Ghent||51.05|3.72
Antwerp||51.22|4.40
Luxembourg|LUX|49.61|6.13
Berlin|BER|52.52|13.41
Munich|MUC|48.14|11.58
Frankfurt|FRA|50.11|8.68
Hamburg|HAM|53.55|9.99
Cologne|CGN|50.94|6.96
Düsseldorf/Dusseldorf|DUS|51.23|6.77
Stuttgart|STR|48.78|9.18
Dresden|DRS|51.05|13.74
Leipzig|LEJ|51.34|12.37
Nuremberg|NUE|49.45|11.08
Heidelberg||49.40|8.67
Zurich/Zürich|ZRH|47.38|8.54
Geneva|GVA|46.20|6.14
Basel|BSL|47.56|7.59
Bern||46.95|7.45
Lucerne||47.05|8.31
Interlaken||46.69|7.86
Zermatt||46.02|7.75
Vienna|VIE|48.21|16.37
Salzburg|SZG|47.81|13.05
Innsbruck|INN|47.27|11.40
Hallstatt||47.56|13.65
Prague|PRG|50.08|14.44
Budapest|BUD|47.50|19.04
Bratislava|BTS|48.15|17.11
Warsaw|WAW WMI|52.23|21.01
Krakow/Kraków|KRK|50.06|19.94
Gdansk/Gdańsk|GDN|54.35|18.65
Copenhagen|CPH|55.68|12.57
Stockholm|ARN BMA|59.33|18.07
Gothenburg|GOT|57.71|11.97
Oslo|OSL|59.91|10.75
Bergen|BGO|60.39|5.32
Tromsø/Tromso|TOS|69.65|18.96
Helsinki|HEL|60.17|24.94
Rovaniemi|RVN|66.50|25.73
Tallinn|TLL|59.44|24.75
Riga|RIX|56.95|24.11
Vilnius|VNO|54.69|25.28
Rome/Roma|FCO CIA|41.90|12.50
Milan/Milano|MXP LIN BGY|45.46|9.19
Venice/Venezia|VCE TSF|45.44|12.32
Florence/Firenze|FLR|43.77|11.26
Pisa|PSA|43.72|10.40
Siena||43.32|11.33
Bologna|BLQ|44.49|11.34
Verona|VRN|45.44|10.99
Turin|TRN|45.07|7.69
Genoa|GOA|44.41|8.93
Cinque Terre||44.13|9.71
Naples/Napoli|NAP|40.85|14.27
Sorrento||40.63|14.37
Amalfi Coast||40.63|14.60
Bari|BRI|41.12|16.87
Palermo|PMO|38.12|13.36
Catania|CTA|37.50|15.09
Taormina||37.85|15.29
Cagliari|CAG|39.22|9.11
Valletta|MLA|35.90|14.51
Athens|ATH|37.98|23.73
Thessaloniki|SKG|40.64|22.94
Santorini|JTR|36.39|25.46
Mykonos|JMK|37.45|25.33
Heraklion|HER|35.34|25.14
Chania|CHQ|35.51|24.02
Rhodes|RHO|36.43|28.22
Corfu|CFU|39.62|19.92
Zagreb|ZAG|45.81|15.98
Split|SPU|43.51|16.44
Dubrovnik|DBV|42.65|18.09
Zadar|ZAD|44.12|15.23
Hvar||43.17|16.44
Ljubljana|LJU|46.06|14.51
Bled||46.37|14.11
Kotor||42.42|18.77
Sarajevo|SJJ|43.86|18.41
Belgrade|BEG|44.79|20.45
Bucharest|OTP|44.43|26.10
Sofia|SOF|42.70|23.32
Tirana|TIA|41.33|19.82
Istanbul|IST SAW|41.01|28.98
Cappadocia/Göreme|NAV ASR|38.64|34.83
Antalya|AYT|36.90|30.71
Izmir|ADB|38.42|27.14
Larnaca|LCA|34.92|33.63
Tbilisi|TBS|41.72|44.79
Yerevan|EVN|40.18|44.51
Marrakech/Marrakesh|RAK|31.63|-7.99
Casablanca|CMN|33.57|-7.59
Fes/Fez|FEZ|34.03|-5.00
Tangier|TNG|35.76|-5.83
Tunis|TUN|36.81|10.18
Cairo|CAI|30.04|31.24
Luxor|LXR|25.69|32.64
Aswan|ASW|24.09|32.90
Nairobi|NBO|-1.29|36.82
Zanzibar|ZNZ|-6.17|39.20
Arusha|JRO|-3.39|36.68
Kigali|KGL|-1.94|30.06
Addis Ababa|ADD|8.98|38.76
Accra|ACC|5.60|-0.19
Dakar|DSS|14.72|-17.47
Cape Town|CPT|-33.92|18.42
Johannesburg|JNB|-26.20|28.05
Durban|DUR|-29.86|31.02
Victoria Falls|VFA|-17.92|25.86
Windhoek|WDH|-22.56|17.07
Mauritius|MRU|-20.35|57.55
Mahé/Seychelles|SEZ|-4.68|55.49
Dubai|DXB DWC|25.20|55.27
Abu Dhabi|AUH|24.45|54.38
Doha|DOH|25.29|51.53
Muscat|MCT|23.59|58.41
Riyadh|RUH|24.71|46.68
Jeddah|JED|21.49|39.19
Tel Aviv|TLV|32.09|34.78
Jerusalem||31.77|35.21
Amman|AMM|31.95|35.93
Petra||30.33|35.44
Beirut|BEY|33.89|35.50
Delhi/New Delhi|DEL|28.61|77.21
Mumbai|BOM|19.08|72.88
Agra||27.18|78.01
Jaipur|JAI|26.91|75.79
Udaipur|UDR|24.59|73.71
Varanasi|VNS|25.32|82.97
Goa|GOI GOX|15.30|74.12
Bangalore/Bengaluru|BLR|12.97|77.59
Chennai|MAA|13.08|80.27
Hyderabad|HYD|17.39|78.49
Kolkata|CCU|22.57|88.36
Kochi|COK|9.93|76.27
Colombo|CMB|6.93|79.86
Kandy||7.29|80.63
Malé/Male/Maldives|MLE|4.18|73.51
Kathmandu|KTM|27.72|85.32
Paro/Thimphu|PBH|27.43|89.42
Dhaka|DAC|23.81|90.41
Tashkent|TAS|41.30|69.24
Samarkand|SKD|39.65|66.96
Tokyo|HND NRT|35.68|139.65
Kyoto||35.01|135.77
Osaka|KIX ITM|34.69|135.50
Nara||34.69|135.80
Hakone||35.23|139.11
Kanazawa|KMQ|36.56|136.66
Takayama||36.15|137.25
Nagoya|NGO|35.18|136.91
Hiroshima|HIJ|34.39|132.46
Fukuoka|FUK|33.59|130.40
Sapporo|CTS|43.06|141.35
Naha/Okinawa|OKA|26.21|127.68
Seoul|ICN GMP|37.57|126.98
Busan|PUS|35.18|129.08
Jeju|CJU|33.50|126.53
Beijing|PEK PKX|39.90|116.41
Shanghai|PVG SHA|31.23|121.47
Guangzhou|CAN|23.13|113.26
Shenzhen|SZX|22.54|114.06
Chengdu|CTU TFU|30.57|104.07
Xi'an/Xian|XIY|34.34|108.94
Guilin|KWL|25.27|110.29
Hong Kong|HKG|22.32|114.17
Macau|MFM|22.20|113.54
Taipei|TPE TSA|25.03|121.57
Ulaanbaatar|UBN|47.89|106.91
Bangkok|BKK DMK|13.76|100.50
Chiang Mai|CNX|18.79|98.99
Chiang Rai|CEI|19.91|99.84
Phuket|HKT|7.88|98.39
Krabi|KBV|8.09|98.91
Koh Samui|USM|9.51|100.01
Koh Phi Phi||7.74|98.77
Luang Prabang|LPQ|19.89|102.14
Vientiane|VTE|17.98|102.63
Hanoi|HAN|21.03|105.85
Ha Long Bay||20.91|107.18
Da Nang|DAD|16.05|108.20
Hoi An||15.88|108.34
Hue|HUI|16.46|107.59
Ho Chi Minh City|SGN|10.82|106.63
Phu Quoc|PQC|10.29|103.98
Siem Reap|REP SAI|13.37|103.84
Phnom Penh|PNH|11.56|104.93
Yangon|RGN|16.87|96.20
Bagan|NYU|21.17|94.86
Singapore|SIN|1.35|103.82
Kuala Lumpur|KUL|3.14|101.69
Penang|PEN|5.41|100.33
Langkawi|LGK|6.35|99.80
Kota Kinabalu|BKI|5.98|116.07
Bali/Denpasar|DPS|-8.67|115.21
Ubud||-8.51|115.26
Jakarta|CGK|-6.21|106.85
Yogyakarta|YIA JOG|-7.80|110.37
Lombok|LOP|-8.65|116.32
Manila|MNL|14.60|120.98
Cebu|CEB|10.32|123.89
Palawan/El Nido|PPS ENI|11.18|119.39
Boracay|MPH KLO|11.97|121.92
Sydney|SYD|-33.87|151.21
Melbourne|MEL|-37.81|144.96
Brisbane|BNE|-27.47|153.03
Cairns|CNS|-16.92|145.77
Perth|PER|-31.95|115.86
Adelaide|ADL|-34.93|138.60
Hobart|HBA|-42.88|147.33
Uluru|AYQ|-25.34|131.04
Auckland|AKL|-36.85|174.76
Wellington|WLG|-41.29|174.78
Christchurch|CHC|-43.53|172.64
Queenstown|ZQN|-45.03|168.66
Rotorua|ROT|-38.14|176.25
Nadi/Fiji|NAN|-17.76|177.44
Papeete/Tahiti|PPT|-17.55|-149.56
Bora Bora|BOB|-16.50|-151.74
Honolulu|HNL|21.31|-157.86
Maui|OGG|20.80|-156.33
Kona|KOA|19.64|-156.00
Kauai|LIH|21.98|-159.37
Anchorage|ANC|61.22|-149.90
Fairbanks|FAI|64.84|-147.72
Seattle|SEA|47.61|-122.33
Portland|PDX|45.52|-122.68
San Francisco|SFO|37.77|-122.42
Oakland|OAK|37.80|-122.27
San Jose|SJC|37.34|-121.89
Los Angeles|LAX BUR|34.05|-118.24
San Diego|SAN|32.72|-117.16
Santa Barbara|SBA|34.42|-119.70
Monterey|MRY|36.60|-121.89
Sacramento|SMF|38.58|-121.49
Napa||38.30|-122.29
Yosemite||37.87|-119.54
Palm Springs|PSP|33.83|-116.55
Las Vegas|LAS|36.17|-115.14
Reno|RNO|39.53|-119.81
Phoenix|PHX|33.45|-112.07
Sedona||34.87|-111.76
Tucson|TUS|32.22|-110.97
Grand Canyon|GCN|36.06|-112.14
Salt Lake City|SLC|40.76|-111.89
Moab||38.57|-109.55
Denver|DEN|39.74|-104.99
Aspen|ASE|39.19|-106.82
Jackson Hole|JAC|43.48|-110.76
Yellowstone||44.43|-110.59
Bozeman|BZN|45.68|-111.04
Boise|BOI|43.62|-116.20
Albuquerque|ABQ|35.08|-106.65
Santa Fe|SAF|35.69|-105.94
Dallas|DFW DAL|32.78|-96.80
Houston|IAH HOU|29.76|-95.37
Austin|AUS|30.27|-97.74
San Antonio|SAT|29.42|-98.49
New Orleans|MSY|29.95|-90.07
Nashville|BNA|36.16|-86.78
Memphis|MEM|35.15|-90.05
Atlanta|ATL|33.75|-84.39
Charleston|CHS|32.78|-79.93
Savannah|SAV|32.08|-81.09
Charlotte|CLT|35.23|-80.84
Raleigh|RDU|35.78|-78.64
Orlando|MCO|28.54|-81.38
Miami|MIA|25.76|-80.19
Fort Lauderdale|FLL|26.12|-80.14
Key West|EYW|24.56|-81.78
Tampa|TPA|27.95|-82.46
Washington|IAD DCA|38.91|-77.04
Baltimore|BWI|39.29|-76.61
Philadelphia|PHL|39.95|-75.17
New York|JFK EWR LGA|40.71|-74.01
Newark||40.74|-74.17
Boston|BOS|42.36|-71.06
Nantucket|ACK|41.28|-70.10
Bar Harbor|BHB|44.39|-68.20
Chicago|ORD MDW|41.88|-87.63
Detroit|DTW|42.33|-83.05
Minneapolis|MSP|44.98|-93.27
Milwaukee|MKE|43.04|-87.91
St. Louis/Saint Louis|STL|38.63|-90.20
Kansas City|MCI|39.10|-94.58
Cleveland|CLE|41.50|-81.69
Pittsburgh|PIT|40.44|-80.00
Cincinnati|CVG|39.10|-84.51
Indianapolis|IND|39.77|-86.16
Vancouver|YVR|49.28|-123.12
Victoria|YYJ|48.43|-123.37
Whistler||50.12|-122.95
Calgary|YYC|51.05|-114.07
Banff||51.18|-115.57
Toronto|YYZ YTZ|43.65|-79.38
Niagara Falls||43.09|-79.08
Ottawa|YOW|45.42|-75.70
Montreal/Montréal|YUL|45.50|-73.57
Quebec City/Québec|YQB|46.81|-71.21
Halifax|YHZ|44.65|-63.58
Mexico City|MEX NLU|19.43|-99.13
Cancun/Cancún|CUN|21.16|-86.85
Tulum|TQO|20.21|-87.47
Playa del Carmen||20.63|-87.07
Mérida/Merida|MID|20.97|-89.59
Oaxaca|OAX|17.07|-96.73
Guadalajara|GDL|20.66|-103.35
Puerto Vallarta|PVR|20.65|-105.23
Cabo San Lucas/Los Cabos|SJD|22.89|-109.92
San Miguel de Allende|BJX|20.91|-100.74
Monterrey|MTY|25.69|-100.32
Antigua Guatemala||14.56|-90.73
Guatemala City|GUA|14.63|-90.51
Belize City|BZE|17.50|-88.20
San Salvador|SAL|13.69|-89.22
Managua|MGA|12.11|-86.24
La Fortuna||10.47|-84.65
Liberia|LIR|10.63|-85.44
Panama City|PTY|8.98|-79.52
Havana|HAV|23.11|-82.37
Nassau|NAS|25.05|-77.36
San Juan|SJU|18.47|-66.11
Punta Cana|PUJ|18.58|-68.40
Santo Domingo|SDQ|18.49|-69.93
Montego Bay|MBJ|18.47|-77.92
Kingston|KIN|17.97|-76.79
Aruba|AUA|12.52|-69.97
Curaçao/Curacao|CUR|12.17|-68.98
Barbados|BGI|13.19|-59.54
St. Lucia/Saint Lucia|UVF SLU|13.91|-60.98
Bogotá/Bogota|BOG|4.71|-74.07
Medellín/Medellin|MDE|6.24|-75.58
Cartagena|CTG|10.39|-75.51
Quito|UIO|-0.18|-78.47
Guayaquil|GYE|-2.19|-79.89
Galápagos/Galapagos|GPS SCY|-0.74|-90.31
Lima|LIM|-12.05|-77.04
Cusco/Cuzco|CUZ|-13.53|-71.97
Machu Picchu/Aguas Calientes||-13.15|-72.53
Arequipa|AQP|-16.41|-71.54
La Paz|LPB|-16.49|-68.12
Uyuni|UYU|-20.46|-66.83
Santiago|SCL|-33.45|-70.67
San Pedro de Atacama|CJC|-22.91|-68.20
Puerto Natales|PNT PUQ|-51.73|-72.51
Buenos Aires|EZE AEP|-34.60|-58.38
Mendoza|MDZ|-32.89|-68.84
Bariloche|BRC|-41.13|-71.31
El Calafate|FTE|-50.34|-72.26
Ushuaia|USH|-54.80|-68.30
Iguazu/Foz do Iguaçu|IGR IGU|-25.70|-54.44
Montevideo|MVD|-34.90|-56.16
Rio de Janeiro|GIG SDU|-22.91|-43.17
São Paulo/Sao Paulo|GRU CGH|-23.55|-46.63
Salvador|SSA|-12.97|-38.50
Florianópolis/Florianopolis|FLN|-27.60|-48.55
Manaus|MAO|-3.12|-60.02
''';
