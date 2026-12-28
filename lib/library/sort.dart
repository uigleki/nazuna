import 'latin.dart';

final _digits = RegExp(r'\d+');
final _latin = RegExp('[a-z]');
final _letter = RegExp(r'\p{L}', unicode: true);

/// A key that sorts names by how a plain keyboard spells them, with symbols and digits first.
///
/// The first character is the group, so [letterOf] always agrees with the order.
String sortKeyOf(String text) {
  final folded = fold(text);
  final latin = toLatin(folded).trimLeft();
  final group = latin.startsWith(_latin)
      ? 1
      : latin.startsWith(_letter)
      ? 2
      : 0;
  // A tab sorts before all that a longer name goes on with
  final key = '$latin\t$folded'.replaceAllMapped(_digits, (m) {
    // Led by its length, a longer number sorts after a shorter one.
    final number = m[0]!.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    return '${String.fromCharCode(0x30 + number.length.clamp(0, 40))}$number';
  });
  return '$group$key';
}

/// The heading a [sortKeyOf] key falls under.
String letterOf(String sortKey) => sortKey.startsWith('0')
    ? '#'
    : String.fromCharCode(sortKey.runes.elementAt(1)).toUpperCase();
