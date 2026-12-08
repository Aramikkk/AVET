/// A card the developer can be thanked on: the bank, the 16 digits and who the card is in the name of.
typedef DonationCard = ({String bank, String number, String holder});

/// The cards shown in About, "Поблагодарить разработчика". A transfer is voluntary and opens nothing in the app.
const donationCards = <DonationCard>[
  (bank: 'Сбербанк', number: '2202205332798831', holder: 'Арам Аракелян'),
  (bank: 'Т-Банк', number: '2200700617588750', holder: 'Арам Аракелян'),
];

/// "2202 2053 3279 8831": a card number in groups of four.
String formatCardNumber(String number) => [
  for (var i = 0; i < number.length; i += 4)
    number.substring(i, i + 4 > number.length ? number.length : i + 4),
].join(' ');

/// Whether [number] passes the Luhn check every bank card number does (a typo in a number on this page is caught by
/// the test).
bool isValidCardNumber(String number) {
  if (!RegExp(r'^\d{13,19}$').hasMatch(number)) return false;
  var sum = 0;
  for (var i = 0; i < number.length; i++) {
    var digit = int.parse(number[number.length - 1 - i]);
    if (i.isOdd) {
      digit *= 2;
      if (digit > 9) digit -= 9;
    }
    sum += digit;
  }
  return sum % 10 == 0;
}
