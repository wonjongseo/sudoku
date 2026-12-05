/// Local opponent board validation; prevents forged counts, not a modified
/// client solving the known puzzle automatically.
class RacePeerBoard {
  RacePeerBoard(List<int> givens, List<int> answer)
    : givens = List.unmodifiable(givens),
      answer = List.unmodifiable(answer),
      board = [...givens];
  final List<int> givens, answer, board;
  int get correct => List.generate(
    81,
    (i) => i,
  ).where((i) => givens[i] == 0 && board[i] == answer[i]).length;
  bool get complete =>
      List.generate(81, (i) => i).every((i) => board[i] == answer[i]);
  bool apply(Object? index, Object? value) {
    if (index is! int ||
        index < 0 ||
        index >= 81 ||
        value is! int ||
        value < 0 ||
        value > 9 ||
        givens[index] != 0 ||
        complete) {
      return false;
    }
    board[index] = value;
    return true;
  }

  bool validFinish(Object? seconds, int observed) {
    return complete &&
        seconds is int &&
        seconds >= 0 &&
        seconds <= 3600 &&
        seconds <= observed + 3 &&
        seconds >= observed - 10;
  }
}
