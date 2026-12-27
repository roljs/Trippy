/// Cities that people travel to, with their airports, so that they can be
/// named and found on the map without asking a service.
class WorldCity {
  final String name;
  final List<String> airports;
  final double lat;
  final double lng;

  /// Its code, such as PT
  final String country;

  const WorldCity(this.name, this.airports, this.lat, this.lng, this.country);

  static final List<WorldCity> all = [
    for (final line in _cities.trim().split('\n'))
      if (line.split('|')
          case [final names, final codes, final lat, final lng, final country])
        for (final name in names.split('/'))
          WorldCity(name, codes.isEmpty ? const [] : codes.split(' '),
              double.parse(lat), double.parse(lng), country),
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

  /// The town named in [text], such as `Porto Campanhã`
  static WorldCity? named(String text) {
    final words = text
        .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
        .where((w) => w.isNotEmpty)
        .toList();
    for (var length = 3; length > 0; length--) {
      for (var i = 0; i + length <= words.length; i++) {
        final city = byName(words.sublist(i, i + length).join(' '));
        if (city != null) return city;
      }
    }
    return null;
  }
}

// name/other name|airports|latitude|longitude|country
const _cities = '''
Lisbon/Lisboa|LIS|38.72|-9.14|PT
Porto/Oporto|OPO|41.15|-8.61|PT
Sintra||38.80|-9.39|PT
Cascais||38.70|-9.42|PT
Lagos||37.10|-8.67|PT
Faro|FAO|37.02|-7.93|PT
Coimbra||40.21|-8.43|PT
Évora/Evora||38.57|-7.91|PT
Funchal|FNC|32.65|-16.91|PT
Ponta Delgada|PDL|37.74|-25.67|PT
Madrid|MAD|40.42|-3.70|ES
Barcelona|BCN|41.39|2.17|ES
Seville/Sevilla|SVQ|37.39|-5.98|ES
Granada|GRX|37.18|-3.60|ES
Córdoba/Cordoba||37.89|-4.78|ES
Málaga/Malaga|AGP|36.72|-4.42|ES
Valencia|VLC|39.47|-0.38|ES
Bilbao|BIO|43.26|-2.93|ES
San Sebastián/San Sebastian|EAS|43.32|-1.98|ES
Toledo||39.86|-4.03|ES
Palma/Palma de Mallorca|PMI|39.57|2.65|ES
Ibiza|IBZ|38.91|1.43|ES
Tenerife|TFS TFN|28.29|-16.63|ES
Las Palmas|LPA|28.12|-15.43|ES
Santiago de Compostela|SCQ|42.88|-8.54|ES
Paris|CDG ORY BVA|48.86|2.35|FR
Nice|NCE|43.71|7.26|FR
Lyon|LYS|45.76|4.84|FR
Marseille|MRS|43.30|5.37|FR
Bordeaux|BOD|44.84|-0.58|FR
Toulouse|TLS|43.60|1.44|FR
Strasbourg|SXB|48.57|7.75|FR
Avignon||43.95|4.81|FR
Monaco||43.74|7.42|MC
London|LHR LGW STN LTN LCY|51.51|-0.13|GB
Edinburgh|EDI|55.95|-3.19|GB
Glasgow|GLA|55.86|-4.25|GB
Manchester|MAN|53.48|-2.24|GB
Liverpool|LPL|53.41|-2.98|GB
Birmingham|BHX|52.49|-1.89|GB
Bristol|BRS|51.45|-2.59|GB
Bath||51.38|-2.36|GB
Oxford||51.75|-1.26|GB
Cambridge||52.21|0.12|GB
York||53.96|-1.08|GB
Belfast|BFS BHD|54.60|-5.93|GB
Dublin|DUB|53.35|-6.26|IE
Galway||53.27|-9.06|IE
Cork|ORK|51.90|-8.47|IE
Reykjavik/Reykjavík|KEF RKV|64.15|-21.94|IS
Amsterdam|AMS|52.37|4.90|NL
Rotterdam|RTM|51.92|4.48|NL
Brussels|BRU CRL|50.85|4.35|BE
Bruges||51.21|3.22|BE
Ghent||51.05|3.72|BE
Antwerp||51.22|4.40|BE
Luxembourg|LUX|49.61|6.13|LU
Berlin|BER|52.52|13.41|DE
Munich|MUC|48.14|11.58|DE
Frankfurt|FRA|50.11|8.68|DE
Hamburg|HAM|53.55|9.99|DE
Cologne|CGN|50.94|6.96|DE
Düsseldorf/Dusseldorf|DUS|51.23|6.77|DE
Stuttgart|STR|48.78|9.18|DE
Dresden|DRS|51.05|13.74|DE
Leipzig|LEJ|51.34|12.37|DE
Nuremberg|NUE|49.45|11.08|DE
Heidelberg||49.40|8.67|DE
Zurich/Zürich|ZRH|47.38|8.54|CH
Geneva|GVA|46.20|6.14|CH
Basel|BSL|47.56|7.59|CH
Bern||46.95|7.45|CH
Lucerne||47.05|8.31|CH
Interlaken||46.69|7.86|CH
Zermatt||46.02|7.75|CH
Vienna|VIE|48.21|16.37|AT
Salzburg|SZG|47.81|13.05|AT
Innsbruck|INN|47.27|11.40|AT
Hallstatt||47.56|13.65|AT
Prague|PRG|50.08|14.44|CZ
Budapest|BUD|47.50|19.04|HU
Bratislava|BTS|48.15|17.11|SK
Warsaw|WAW WMI|52.23|21.01|PL
Krakow/Kraków|KRK|50.06|19.94|PL
Gdansk/Gdańsk|GDN|54.35|18.65|PL
Copenhagen|CPH|55.68|12.57|DK
Stockholm|ARN BMA|59.33|18.07|SE
Gothenburg|GOT|57.71|11.97|SE
Oslo|OSL|59.91|10.75|NO
Bergen|BGO|60.39|5.32|NO
Tromsø/Tromso|TOS|69.65|18.96|NO
Helsinki|HEL|60.17|24.94|FI
Rovaniemi|RVN|66.50|25.73|FI
Tallinn|TLL|59.44|24.75|EE
Riga|RIX|56.95|24.11|LV
Vilnius|VNO|54.69|25.28|LT
Rome/Roma|FCO CIA|41.90|12.50|IT
Milan/Milano|MXP LIN BGY|45.46|9.19|IT
Venice/Venezia|VCE TSF|45.44|12.32|IT
Florence/Firenze|FLR|43.77|11.26|IT
Pisa|PSA|43.72|10.40|IT
Siena||43.32|11.33|IT
Bologna|BLQ|44.49|11.34|IT
Verona|VRN|45.44|10.99|IT
Turin|TRN|45.07|7.69|IT
Genoa|GOA|44.41|8.93|IT
Cinque Terre||44.13|9.71|IT
Naples/Napoli|NAP|40.85|14.27|IT
Sorrento||40.63|14.37|IT
Amalfi Coast||40.63|14.60|IT
Bari|BRI|41.12|16.87|IT
Palermo|PMO|38.12|13.36|IT
Catania|CTA|37.50|15.09|IT
Taormina||37.85|15.29|IT
Cagliari|CAG|39.22|9.11|IT
Valletta|MLA|35.90|14.51|MT
Athens|ATH|37.98|23.73|GR
Thessaloniki|SKG|40.64|22.94|GR
Santorini|JTR|36.39|25.46|GR
Mykonos|JMK|37.45|25.33|GR
Heraklion|HER|35.34|25.14|GR
Chania|CHQ|35.51|24.02|GR
Rhodes|RHO|36.43|28.22|GR
Corfu|CFU|39.62|19.92|GR
Zagreb|ZAG|45.81|15.98|HR
Split|SPU|43.51|16.44|HR
Dubrovnik|DBV|42.65|18.09|HR
Zadar|ZAD|44.12|15.23|HR
Hvar||43.17|16.44|HR
Ljubljana|LJU|46.06|14.51|SI
Bled||46.37|14.11|SI
Kotor||42.42|18.77|ME
Sarajevo|SJJ|43.86|18.41|BA
Belgrade|BEG|44.79|20.45|RS
Bucharest|OTP|44.43|26.10|RO
Sofia|SOF|42.70|23.32|BG
Tirana|TIA|41.33|19.82|AL
Istanbul|IST SAW|41.01|28.98|TR
Cappadocia/Göreme|NAV ASR|38.64|34.83|TR
Antalya|AYT|36.90|30.71|TR
Izmir|ADB|38.42|27.14|TR
Larnaca|LCA|34.92|33.63|CY
Tbilisi|TBS|41.72|44.79|GE
Yerevan|EVN|40.18|44.51|AM
Marrakech/Marrakesh|RAK|31.63|-7.99|MA
Casablanca|CMN|33.57|-7.59|MA
Fes/Fez|FEZ|34.03|-5.00|MA
Tangier|TNG|35.76|-5.83|MA
Tunis|TUN|36.81|10.18|TN
Cairo|CAI|30.04|31.24|EG
Luxor|LXR|25.69|32.64|EG
Aswan|ASW|24.09|32.90|EG
Nairobi|NBO|-1.29|36.82|KE
Zanzibar|ZNZ|-6.17|39.20|TZ
Arusha|JRO|-3.39|36.68|TZ
Kigali|KGL|-1.94|30.06|RW
Addis Ababa|ADD|8.98|38.76|ET
Accra|ACC|5.60|-0.19|GH
Dakar|DSS|14.72|-17.47|SN
Cape Town|CPT|-33.92|18.42|ZA
Johannesburg|JNB|-26.20|28.05|ZA
Durban|DUR|-29.86|31.02|ZA
Victoria Falls|VFA|-17.92|25.86|ZW
Windhoek|WDH|-22.56|17.07|NA
Mauritius|MRU|-20.35|57.55|MU
Mahé/Seychelles|SEZ|-4.68|55.49|SC
Dubai|DXB DWC|25.20|55.27|AE
Abu Dhabi|AUH|24.45|54.38|AE
Doha|DOH|25.29|51.53|QA
Muscat|MCT|23.59|58.41|OM
Riyadh|RUH|24.71|46.68|SA
Jeddah|JED|21.49|39.19|SA
Tel Aviv|TLV|32.09|34.78|IL
Jerusalem||31.77|35.21|IL
Amman|AMM|31.95|35.93|JO
Petra||30.33|35.44|JO
Beirut|BEY|33.89|35.50|LB
Delhi/New Delhi|DEL|28.61|77.21|IN
Mumbai|BOM|19.08|72.88|IN
Agra||27.18|78.01|IN
Jaipur|JAI|26.91|75.79|IN
Udaipur|UDR|24.59|73.71|IN
Varanasi|VNS|25.32|82.97|IN
Goa|GOI GOX|15.30|74.12|IN
Bangalore/Bengaluru|BLR|12.97|77.59|IN
Chennai|MAA|13.08|80.27|IN
Hyderabad|HYD|17.39|78.49|IN
Kolkata|CCU|22.57|88.36|IN
Kochi|COK|9.93|76.27|IN
Colombo|CMB|6.93|79.86|LK
Kandy||7.29|80.63|LK
Malé/Male/Maldives|MLE|4.18|73.51|MV
Kathmandu|KTM|27.72|85.32|NP
Paro/Thimphu|PBH|27.43|89.42|BT
Dhaka|DAC|23.81|90.41|BD
Tashkent|TAS|41.30|69.24|UZ
Samarkand|SKD|39.65|66.96|UZ
Tokyo|HND NRT|35.68|139.65|JP
Kyoto||35.01|135.77|JP
Osaka|KIX ITM|34.69|135.50|JP
Nara||34.69|135.80|JP
Hakone||35.23|139.11|JP
Kanazawa|KMQ|36.56|136.66|JP
Takayama||36.15|137.25|JP
Nagoya|NGO|35.18|136.91|JP
Hiroshima|HIJ|34.39|132.46|JP
Fukuoka|FUK|33.59|130.40|JP
Sapporo|CTS|43.06|141.35|JP
Naha/Okinawa|OKA|26.21|127.68|JP
Seoul|ICN GMP|37.57|126.98|KR
Busan|PUS|35.18|129.08|KR
Jeju|CJU|33.50|126.53|KR
Beijing|PEK PKX|39.90|116.41|CN
Shanghai|PVG SHA|31.23|121.47|CN
Guangzhou|CAN|23.13|113.26|CN
Shenzhen|SZX|22.54|114.06|CN
Chengdu|CTU TFU|30.57|104.07|CN
Xi'an/Xian|XIY|34.34|108.94|CN
Guilin|KWL|25.27|110.29|CN
Hong Kong|HKG|22.32|114.17|HK
Macau|MFM|22.20|113.54|MO
Taipei|TPE TSA|25.03|121.57|TW
Ulaanbaatar|UBN|47.89|106.91|MN
Bangkok|BKK DMK|13.76|100.50|TH
Chiang Mai|CNX|18.79|98.99|TH
Chiang Rai|CEI|19.91|99.84|TH
Phuket|HKT|7.88|98.39|TH
Krabi|KBV|8.09|98.91|TH
Koh Samui|USM|9.51|100.01|TH
Koh Phi Phi||7.74|98.77|TH
Luang Prabang|LPQ|19.89|102.14|LA
Vientiane|VTE|17.98|102.63|LA
Hanoi|HAN|21.03|105.85|VN
Ha Long Bay||20.91|107.18|VN
Da Nang|DAD|16.05|108.20|VN
Hoi An||15.88|108.34|VN
Hue|HUI|16.46|107.59|VN
Ho Chi Minh City|SGN|10.82|106.63|VN
Phu Quoc|PQC|10.29|103.98|VN
Siem Reap|REP SAI|13.37|103.84|KH
Phnom Penh|PNH|11.56|104.93|KH
Yangon|RGN|16.87|96.20|MM
Bagan|NYU|21.17|94.86|MM
Singapore|SIN|1.35|103.82|SG
Kuala Lumpur|KUL|3.14|101.69|MY
Penang|PEN|5.41|100.33|MY
Langkawi|LGK|6.35|99.80|MY
Kota Kinabalu|BKI|5.98|116.07|MY
Bali/Denpasar|DPS|-8.67|115.21|ID
Ubud||-8.51|115.26|ID
Jakarta|CGK|-6.21|106.85|ID
Yogyakarta|YIA JOG|-7.80|110.37|ID
Lombok|LOP|-8.65|116.32|ID
Manila|MNL|14.60|120.98|PH
Cebu|CEB|10.32|123.89|PH
Palawan/El Nido|PPS ENI|11.18|119.39|PH
Boracay|MPH KLO|11.97|121.92|PH
Sydney|SYD|-33.87|151.21|AU
Melbourne|MEL|-37.81|144.96|AU
Brisbane|BNE|-27.47|153.03|AU
Cairns|CNS|-16.92|145.77|AU
Perth|PER|-31.95|115.86|AU
Adelaide|ADL|-34.93|138.60|AU
Hobart|HBA|-42.88|147.33|AU
Uluru|AYQ|-25.34|131.04|AU
Auckland|AKL|-36.85|174.76|NZ
Wellington|WLG|-41.29|174.78|NZ
Christchurch|CHC|-43.53|172.64|NZ
Queenstown|ZQN|-45.03|168.66|NZ
Rotorua|ROT|-38.14|176.25|NZ
Nadi/Fiji|NAN|-17.76|177.44|FJ
Papeete/Tahiti|PPT|-17.55|-149.56|PF
Bora Bora|BOB|-16.50|-151.74|PF
Honolulu|HNL|21.31|-157.86|US
Maui|OGG|20.80|-156.33|US
Kona|KOA|19.64|-156.00|US
Kauai|LIH|21.98|-159.37|US
Anchorage|ANC|61.22|-149.90|US
Fairbanks|FAI|64.84|-147.72|US
Seattle|SEA|47.61|-122.33|US
Portland|PDX|45.52|-122.68|US
San Francisco|SFO|37.77|-122.42|US
Oakland|OAK|37.80|-122.27|US
San Jose|SJC|37.34|-121.89|US
Los Angeles|LAX BUR|34.05|-118.24|US
San Diego|SAN|32.72|-117.16|US
Santa Barbara|SBA|34.42|-119.70|US
Monterey|MRY|36.60|-121.89|US
Sacramento|SMF|38.58|-121.49|US
Napa||38.30|-122.29|US
Yosemite||37.87|-119.54|US
Palm Springs|PSP|33.83|-116.55|US
Las Vegas|LAS|36.17|-115.14|US
Reno|RNO|39.53|-119.81|US
Phoenix|PHX|33.45|-112.07|US
Sedona||34.87|-111.76|US
Tucson|TUS|32.22|-110.97|US
Grand Canyon|GCN|36.06|-112.14|US
Salt Lake City|SLC|40.76|-111.89|US
Moab||38.57|-109.55|US
Denver|DEN|39.74|-104.99|US
Aspen|ASE|39.19|-106.82|US
Jackson Hole|JAC|43.48|-110.76|US
Yellowstone||44.43|-110.59|US
Bozeman|BZN|45.68|-111.04|US
Boise|BOI|43.62|-116.20|US
Albuquerque|ABQ|35.08|-106.65|US
Santa Fe|SAF|35.69|-105.94|US
Dallas|DFW DAL|32.78|-96.80|US
Houston|IAH HOU|29.76|-95.37|US
Austin|AUS|30.27|-97.74|US
San Antonio|SAT|29.42|-98.49|US
New Orleans|MSY|29.95|-90.07|US
Nashville|BNA|36.16|-86.78|US
Memphis|MEM|35.15|-90.05|US
Atlanta|ATL|33.75|-84.39|US
Charleston|CHS|32.78|-79.93|US
Savannah|SAV|32.08|-81.09|US
Charlotte|CLT|35.23|-80.84|US
Raleigh|RDU|35.78|-78.64|US
Orlando|MCO|28.54|-81.38|US
Miami|MIA|25.76|-80.19|US
Fort Lauderdale|FLL|26.12|-80.14|US
Key West|EYW|24.56|-81.78|US
Tampa|TPA|27.95|-82.46|US
Washington|IAD DCA|38.91|-77.04|US
Baltimore|BWI|39.29|-76.61|US
Philadelphia|PHL|39.95|-75.17|US
New York|JFK EWR LGA|40.71|-74.01|US
Newark||40.74|-74.17|US
Boston|BOS|42.36|-71.06|US
Nantucket|ACK|41.28|-70.10|US
Bar Harbor|BHB|44.39|-68.20|US
Chicago|ORD MDW|41.88|-87.63|US
Detroit|DTW|42.33|-83.05|US
Minneapolis|MSP|44.98|-93.27|US
Milwaukee|MKE|43.04|-87.91|US
St. Louis/Saint Louis|STL|38.63|-90.20|US
Kansas City|MCI|39.10|-94.58|US
Cleveland|CLE|41.50|-81.69|US
Pittsburgh|PIT|40.44|-80.00|US
Cincinnati|CVG|39.10|-84.51|US
Indianapolis|IND|39.77|-86.16|US
Vancouver|YVR|49.28|-123.12|CA
Victoria|YYJ|48.43|-123.37|CA
Whistler||50.12|-122.95|CA
Calgary|YYC|51.05|-114.07|CA
Banff||51.18|-115.57|CA
Toronto|YYZ YTZ|43.65|-79.38|CA
Niagara Falls||43.09|-79.08|CA
Ottawa|YOW|45.42|-75.70|CA
Montreal/Montréal|YUL|45.50|-73.57|CA
Quebec City/Québec|YQB|46.81|-71.21|CA
Halifax|YHZ|44.65|-63.58|CA
Mexico City|MEX NLU|19.43|-99.13|MX
Cancun/Cancún|CUN|21.16|-86.85|MX
Tulum|TQO|20.21|-87.47|MX
Playa del Carmen||20.63|-87.07|MX
Mérida/Merida|MID|20.97|-89.59|MX
Oaxaca|OAX|17.07|-96.73|MX
Guadalajara|GDL|20.66|-103.35|MX
Puerto Vallarta|PVR|20.65|-105.23|MX
Cabo San Lucas/Los Cabos|SJD|22.89|-109.92|MX
San Miguel de Allende|BJX|20.91|-100.74|MX
Monterrey|MTY|25.69|-100.32|MX
Antigua Guatemala||14.56|-90.73|GT
Guatemala City|GUA|14.63|-90.51|GT
Belize City|BZE|17.50|-88.20|BZ
San Salvador|SAL|13.69|-89.22|SV
Managua|MGA|12.11|-86.24|NI
La Fortuna||10.47|-84.65|CR
Liberia|LIR|10.63|-85.44|CR
San José|SJO|9.93|-84.08|CR
Panama City|PTY|8.98|-79.52|PA
Havana|HAV|23.11|-82.37|CU
Nassau|NAS|25.05|-77.36|BS
San Juan|SJU|18.47|-66.11|PR
Punta Cana|PUJ|18.58|-68.40|DO
Santo Domingo|SDQ|18.49|-69.93|DO
Montego Bay|MBJ|18.47|-77.92|JM
Kingston|KIN|17.97|-76.79|JM
Aruba|AUA|12.52|-69.97|AW
Curaçao/Curacao|CUR|12.17|-68.98|CW
Barbados|BGI|13.19|-59.54|BB
St. Lucia/Saint Lucia|UVF SLU|13.91|-60.98|LC
Bogotá/Bogota|BOG|4.71|-74.07|CO
Medellín/Medellin|MDE|6.24|-75.58|CO
Cartagena|CTG|10.39|-75.51|CO
Quito|UIO|-0.18|-78.47|EC
Guayaquil|GYE|-2.19|-79.89|EC
Galápagos/Galapagos|GPS SCY|-0.74|-90.31|EC
Lima|LIM|-12.05|-77.04|PE
Cusco/Cuzco|CUZ|-13.53|-71.97|PE
Machu Picchu/Aguas Calientes||-13.15|-72.53|PE
Arequipa|AQP|-16.41|-71.54|PE
La Paz|LPB|-16.49|-68.12|BO
Uyuni|UYU|-20.46|-66.83|BO
Santiago|SCL|-33.45|-70.67|CL
San Pedro de Atacama|CJC|-22.91|-68.20|CL
Puerto Natales|PNT PUQ|-51.73|-72.51|CL
Buenos Aires|EZE AEP|-34.60|-58.38|AR
Mendoza|MDZ|-32.89|-68.84|AR
Bariloche|BRC|-41.13|-71.31|AR
El Calafate|FTE|-50.34|-72.26|AR
Ushuaia|USH|-54.80|-68.30|AR
Iguazu/Foz do Iguaçu|IGR IGU|-25.70|-54.44|AR
Montevideo|MVD|-34.90|-56.16|UY
Rio de Janeiro|GIG SDU|-22.91|-43.17|BR
São Paulo/Sao Paulo|GRU CGH|-23.55|-46.63|BR
Salvador|SSA|-12.97|-38.50|BR
Florianópolis/Florianopolis|FLN|-27.60|-48.55|BR
Manaus|MAO|-3.12|-60.02|BR
''';
