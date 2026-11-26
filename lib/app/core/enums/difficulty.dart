enum Difficulty { easy, medium, hard, expert }

extension DifficultyLabel on Difficulty {
  String get translationKey => switch (this) {
    Difficulty.easy => 'easy',
    Difficulty.medium => 'medium',
    Difficulty.hard => 'hard',
    Difficulty.expert => 'expert',
  };

  String get label => switch (this) {
    Difficulty.easy => '하',
    Difficulty.medium => '중',
    Difficulty.hard => '상',
    Difficulty.expert => '최상',
  };

  String get englishLabel => switch (this) {
    Difficulty.easy => 'Easy',
    Difficulty.medium => 'Medium',
    Difficulty.hard => 'Hard',
    Difficulty.expert => 'Expert',
  };
}

extension DifficultyProfile on Difficulty {
  int get clues => switch (this) {
    Difficulty.easy => 42,
    Difficulty.medium => 36,
    Difficulty.hard => 31,
    Difficulty.expert => 27,
  };

  (int, int) get scoreRange => switch (this) {
    Difficulty.easy => (39, 44),
    Difficulty.medium => (45, 64),
    Difficulty.hard => (65, 99),
    Difficulty.expert => (100, 2000),
  };
}
