import 'package:daily_sudoku/app/features/race_peer_board.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('peer cannot change givens or claim finish before solving', () {
    final solution = List.generate(81, (i) => i % 9 + 1);
    final givens = [...solution]
      ..[0] = 0
      ..[1] = 0;
    final peer = RacePeerBoard(givens, solution);
    expect(peer.apply(2, 0), isFalse);
    expect(peer.apply(-1, 1), isFalse);
    expect(peer.apply(0, 10), isFalse);
    expect(peer.validFinish(3, 3), isFalse);
    expect(peer.apply(0, 1), isTrue);
    expect(peer.correct, 1);
    expect(peer.apply(1, 2), isTrue);
    expect(peer.validFinish(3, 30), isFalse);
    expect(peer.validFinish(30, 30), isTrue);
    expect(peer.apply(0, 0), isFalse);
  });
}
