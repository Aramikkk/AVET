/// The cities the user can put themselves in by hand (a tap on their name on Atlas's map), when the phone's own place is
/// wrong: a car whose SIM card tells a city a thousand kilometres away, a spoofed satellite signal.
class HomeCity {
  const HomeCity(this.name, this.lat, this.lon);

  final String name;
  final double lat;
  final double lon;
}

const homeCities = <HomeCity>[
  HomeCity('Абакан', 53.72, 91.43),
  HomeCity('Альметьевск', 54.90, 52.30),
  HomeCity('Архангельск', 64.54, 40.54),
  HomeCity('Астрахань', 46.35, 48.04),
  HomeCity('Барнаул', 53.35, 83.77),
  HomeCity('Белгород', 50.60, 36.59),
  HomeCity('Благовещенск', 50.29, 127.53),
  HomeCity('Брянск', 53.25, 34.37),
  HomeCity('Великий Новгород', 58.52, 31.27),
  HomeCity('Владивосток', 43.12, 131.89),
  HomeCity('Владикавказ', 43.02, 44.68),
  HomeCity('Владимир', 56.13, 40.41),
  HomeCity('Волгоград', 48.71, 44.51),
  HomeCity('Волжский', 48.79, 44.75),
  HomeCity('Вологда', 59.22, 39.89),
  HomeCity('Воронеж', 51.67, 39.18),
  HomeCity('Грозный', 43.32, 45.69),
  HomeCity('Дзержинск', 56.24, 43.46),
  HomeCity('Екатеринбург', 56.84, 60.61),
  HomeCity('Зеленодольск', 55.85, 48.50),
  HomeCity('Иваново', 57.00, 40.97),
  HomeCity('Ижевск', 56.85, 53.20),
  HomeCity('Иркутск', 52.29, 104.30),
  HomeCity('Йошкар-Ола', 56.63, 47.89),
  HomeCity('Казань', 55.79, 49.12),
  HomeCity('Калининград', 54.71, 20.51),
  HomeCity('Калуга', 54.51, 36.26),
  HomeCity('Кемерово', 55.35, 86.09),
  HomeCity('Киров', 58.60, 49.67),
  HomeCity('Кострома', 57.77, 40.93),
  HomeCity('Краснодар', 45.04, 38.98),
  HomeCity('Красноярск', 56.01, 92.87),
  HomeCity('Курган', 55.45, 65.34),
  HomeCity('Курск', 51.73, 36.19),
  HomeCity('Липецк', 52.61, 39.57),
  HomeCity('Магнитогорск', 53.41, 59.03),
  HomeCity('Махачкала', 42.98, 47.50),
  HomeCity('Минеральные Воды', 44.21, 43.14),
  HomeCity('Москва', 55.75, 37.62),
  HomeCity('Мурманск', 68.97, 33.07),
  HomeCity('Набережные Челны', 55.74, 52.40),
  HomeCity('Нальчик', 43.49, 43.61),
  HomeCity('Нижневартовск', 60.94, 76.57),
  HomeCity('Нижнекамск', 55.63, 51.82),
  HomeCity('Нижний Новгород', 56.33, 44.00),
  HomeCity('Нижний Тагил', 57.92, 59.97),
  HomeCity('Новокузнецк', 53.76, 87.11),
  HomeCity('Новороссийск', 44.72, 37.77),
  HomeCity('Новосибирск', 55.03, 82.92),
  HomeCity('Омск', 54.99, 73.37),
  HomeCity('Орёл', 52.97, 36.07),
  HomeCity('Оренбург', 51.77, 55.10),
  HomeCity('Пенза', 53.20, 45.00),
  HomeCity('Пермь', 58.01, 56.23),
  HomeCity('Петрозаводск', 61.79, 34.35),
  HomeCity('Псков', 57.82, 28.33),
  HomeCity('Пятигорск', 44.05, 43.06),
  HomeCity('Ростов-на-Дону', 47.24, 39.71),
  HomeCity('Рязань', 54.63, 39.74),
  HomeCity('Самара', 53.20, 50.15),
  HomeCity('Санкт-Петербург', 59.94, 30.31),
  HomeCity('Саранск', 54.19, 45.18),
  HomeCity('Саратов', 51.53, 46.03),
  HomeCity('Севастополь', 44.62, 33.53),
  HomeCity('Симферополь', 44.95, 34.10),
  HomeCity('Смоленск', 54.78, 32.05),
  HomeCity('Сочи', 43.60, 39.73),
  HomeCity('Ставрополь', 45.04, 41.97),
  HomeCity('Стерлитамак', 53.63, 55.95),
  HomeCity('Сургут', 61.25, 73.42),
  HomeCity('Сыктывкар', 61.67, 50.81),
  HomeCity('Таганрог', 47.22, 38.92),
  HomeCity('Тамбов', 52.72, 41.45),
  HomeCity('Тверь', 56.86, 35.90),
  HomeCity('Тольятти', 53.51, 49.42),
  HomeCity('Томск', 56.50, 84.97),
  HomeCity('Тула', 54.19, 37.62),
  HomeCity('Тюмень', 57.15, 65.54),
  HomeCity('Улан-Удэ', 51.83, 107.58),
  HomeCity('Ульяновск', 54.31, 48.40),
  HomeCity('Уфа', 54.74, 55.97),
  HomeCity('Хабаровск', 48.48, 135.07),
  HomeCity('Чебоксары', 56.14, 47.25),
  HomeCity('Челябинск', 55.16, 61.40),
  HomeCity('Череповец', 59.13, 37.90),
  HomeCity('Чита', 52.03, 113.50),
  HomeCity('Южно-Сахалинск', 46.96, 142.73),
  HomeCity('Якутск', 62.03, 129.73),
  HomeCity('Ярославль', 57.63, 39.87),
];

/// The cities whose name holds [query] (ё read as е), those beginning with it first; all of them for an empty one.
List<HomeCity> findCities(String query) {
  String plain(String s) => s.trim().toLowerCase().replaceAll('ё', 'е');
  final q = plain(query);
  if (q.isEmpty) return homeCities;
  final begin = <HomeCity>[], hold = <HomeCity>[];
  for (final c in homeCities) {
    final n = plain(c.name);
    if (n.startsWith(q)) {
      begin.add(c);
    } else if (n.contains(q)) {
      hold.add(c);
    }
  }
  return [...begin, ...hold];
}
