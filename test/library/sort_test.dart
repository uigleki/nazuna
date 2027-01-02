import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/library/sort.dart';

void main() {
  for (final (name, letter) in const [
    ('Hello', 'H'), ('Éclair', 'E'), ('Øre', 'O'), ('βios', 'B'), //
    ('Борис', 'B'), ('さよなら', 'S'), ('夢笑顔', 'M'), ('한국', 'H'),
    ('海棠仙', 'H'), ('A\nB', 'A'), //
    ('9', '#'), ('「打上花火」', '#'), ('っ', '#'), ('', '#'),
  ]) {
    test('"$name" is under $letter', () {
      expect(letterOf(sortKeyOf(name)), letter);
    });
  }

  for (final (what, sorted) in const [
    ('symbols and digits before letters', ['#1', '1', 'A']),
    ('numbers by their value', ['Track 2', 'Track 10', 'Track 010 b']),
    ('every script by how it is spelled', ['海棠仙', '한국', 'Hello', '夢笑顔']),
    (
      'a name before the longer ones that start with it',
      ['Hello', 'Hello 2', 'Hello Again', 'Hello!', '你好', '你好吗'],
    ),
  ]) {
    test('sorts $what', () {
      final names = [...sorted.reversed]
        ..sort((a, b) => sortKeyOf(a).compareTo(sortKeyOf(b)));
      expect(names, sorted);
    });
  }
}
