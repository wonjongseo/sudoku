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
