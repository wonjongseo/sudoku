import 'dart:async';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';
import 'app/core/enums/difficulty.dart';
import 'app/data/models/game_state.dart';
import 'app/services/storage/local_store.dart';
import 'app/services/purchases/support_service.dart';
import 'app/sudoku/engine/sudoku_engine.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Get.put(LocalStore(), permanent: true);
  Get.put(SupportService(), permanent: true);
  runApp(const SudokuApp());
}

Map<String, Object?> _generatePuzzleInBackground(Map<String, int> args) {
  final puzzle = SudokuEngine.generate(
    seed: args['seed']!,
    clues: args['clues']!,
  );
  return {
    'puzzle': puzzle,
    'solution': SudokuEngine.solveCopy(puzzle),
    'logicScore': SudokuEngine.rateDifficulty(puzzle),
  };
}

class SudokuApp extends StatefulWidget {
  const SudokuApp({super.key});
  @override
  State<SudokuApp> createState() => _SudokuAppState();
}

class _SudokuAppState extends State<SudokuApp> {
  ThemeMode themeMode = ThemeMode.system;
  String localeCode = 'system';
  @override
  Widget build(BuildContext context) => GetMaterialApp(
    title: 'Sudoku',
    debugShowCheckedModeBanner: false,
    themeMode: themeMode,
    theme: AppThemes.light,
    darkTheme: AppThemes.dark,
    locale: localeCode == 'system' ? Get.deviceLocale : Locale(localeCode),
    fallbackLocale: const Locale('en'),
    translations: AppTranslations(),
    home: AppShell(
      onTheme: (v) => setState(() => themeMode = v),
      onLocale: (v) => setState(() => localeCode = v),
    ),
  );
}

class AppThemes {
  static ThemeData get light => _make(Brightness.light);
  static ThemeData get dark => _make(Brightness.dark);
  static ThemeData _make(Brightness brightness) {
    const accent = Color(0xff79d6a2);
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
      surface: dark ? const Color(0xff11151b) : const Color(0xfff5f7fa),
      onSurface: dark ? const Color(0xfff2f5f8) : const Color(0xff1b2430),
      primary: dark ? accent : const Color(0xff236448),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: dark
          ? const Color(0xff101319)
          : const Color(0xfff5f7fa),
      dividerColor: dark ? const Color(0xff38414d) : const Color(0xffd6dce3),
      textTheme: Typography.material2021().white.apply(
        bodyColor: dark ? const Color(0xfff2f5f8) : const Color(0xff1b2430),
        displayColor: dark ? const Color(0xfff2f5f8) : const Color(0xff1b2430),
      ),
      cardTheme: CardThemeData(
        color: dark ? const Color(0xff1b2029) : Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    );
  }
}

class AppTranslations extends Translations {
  static const Map<String, Map<String, String>> _all = {
    'en': {
      'appTitle': 'Daily Sudoku',
      'today': 'Daily puzzle',
      'dailyTag': 'SAME PUZZLE WORLDWIDE · UTC',
      'play': 'Play',
      'records': 'Records',
      'settings': 'Settings',
      'continue': 'Continue',
      'newGame': 'New game',
      'daily': 'Daily challenge',
      'difficulty': 'Difficulty',
      'generating': 'Creating your puzzle…',
      'easy': 'Easy',
      'answer': 'Hint / answer',
      'autoNotes': 'Auto notes',
      'medium': 'Medium',
      'hard': 'Hard',
      'expert': 'Expert',
      'notes': 'Notes',
      'erase': 'Erase',
      'undo': 'Undo',
      'redo': 'Redo',
      'hint': 'Hint',
      'pause': 'Pause',
      'resume': 'Resume',
      'mistakes': 'Mistakes',
      'hints': 'Hints',
      'remaining': 'remaining',
      'gameOver': 'Game over',
      'completed': 'Puzzle complete',
      'result': 'Game result',
      'time': 'Time',
      'share': 'Share result',
      'saved': 'Progress saved on this device',
      'theme': 'Theme',
      'system': 'System',
      'light': 'Light',
      'dark': 'Dark',
      'language': 'Language',
      'systemLanguage': 'Follow device',
      'colorMode': 'Color-friendly palette',
      'autoNotesDesc': 'Fill notes automatically',
      'understood': 'Got it',
      'newPuzzle': 'New puzzle',
      'resumeQuestion': 'Continue your saved game?',
      'yes': 'Continue',
      'no': 'New game',
      'hintExplanation': 'A valid answer for this square is',
      'hintCells': 'Cells to inspect',
      'hintUnavailable': 'No supported logical move was found.',
      'hintNakedSingle': 'Naked single: only one candidate fits this cell.',
      'hintHiddenSingle':
          'Hidden single: this digit has only one place in the row, column, or box.',
      'hintLockedCandidates':
          'Locked candidates: this digit is confined to one line within the box.',
      'hintNakedPair':
          'Naked pair: these two cells share the same two candidates.',
      'hintHiddenPair':
          'Hidden pair: these two digits can only occupy these two cells.',
      'support': 'Support the developers',
      'supportDesc': 'Optional one-time contribution. No gameplay advantage.',
      'supportUnavailable':
          'Support products are not configured in the stores yet.',
      'restorePurchases': 'Restore purchases',
      'supportThanks': 'Thank you for your support!',
      'purchaseFailed': 'The purchase could not be completed.',
      'gamePaused': 'Game paused',
      'todayDone': 'Daily challenge completed',
      'games': 'Games',
      'wins': 'Completed',
      'best': 'Best time',
      'average': 'Average time',
      'streak': 'Daily streak',
      'customize': 'Customize',
      'mistakeLimit': 'Practice mode',
      'practiceDesc': 'No game over after mistakes',
      'timer': 'Show timer',
      'duplicates': 'Highlight equal numbers',
      'background': 'Background theme',
      'apply': 'Apply',
    },
    'ko': {
      'appTitle': '매일 스도쿠',
      'today': '오늘의 퍼즐',
      'dailyTag': '전 세계 공통 퍼즐 · UTC 기준',
      'play': '플레이',
      'records': '기록',
      'settings': '설정',
      'continue': '이어하기',
      'newGame': '새 게임',
      'daily': '데일리 챌린지',
      'difficulty': '난이도',
      'generating': '퍼즐을 만들고 있어요…',
      'easy': '하',
      'answer': '정답',
      'autoNotes': '자동메모',
      'medium': '중',
      'hard': '상',
      'expert': '최상',
      'notes': '메모',
      'erase': '지우기',
      'undo': '되돌리기',
      'redo': '다시 실행',
      'hint': '힌트',
      'pause': '일시정지',
      'resume': '계속하기',
      'mistakes': '오답',
      'hints': '힌트',
      'remaining': '남음',
      'gameOver': '게임 종료',
      'completed': '퍼즐 완료',
      'result': '게임 결과',
      'time': '시간',
      'share': '결과 공유',
      'saved': '진행 상황이 이 기기에 저장됩니다',
      'theme': '테마',
      'system': '시스템 설정',
      'light': '라이트',
      'dark': '다크',
      'language': '언어',
      'systemLanguage': '기기 설정 따르기',
      'colorMode': '색약 친화 팔레트',
      'autoNotesDesc': '빈칸 후보를 자동 입력',
      'understood': '알겠어요',
      'newPuzzle': '새 퍼즐',
      'resumeQuestion': '저장된 게임을 이어할까요?',
      'yes': '이어하기',
      'no': '새 게임',
      'hintExplanation': '이 칸에 들어갈 수 있는 숫자는',
      'hintCells': '확인할 칸',
      'hintUnavailable': '현재 지원하는 논리 풀이 단계를 찾지 못했어요.',
      'hintNakedSingle': '단일 후보: 이 칸에 들어갈 후보 숫자가 하나뿐이에요.',
      'hintHiddenSingle': '숨은 단일 후보: 행·열·박스에서 이 숫자가 들어갈 자리가 한 곳뿐이에요.',
      'hintLockedCandidates': '잠금 후보: 박스 안의 후보가 한 행 또는 열에만 있어요.',
      'hintNakedPair': '네이키드 페어: 두 칸에 같은 두 후보만 남았어요.',
      'hintHiddenPair': '히든 페어: 두 숫자가 이 두 칸에만 들어갈 수 있어요.',
      'support': '개발자 후원',
      'supportDesc': '선택형 일회 후원입니다. 게임상 이점은 제공하지 않아요.',
      'supportUnavailable': '스토어 후원 상품이 아직 설정되지 않았어요.',
      'restorePurchases': '구매 복원',
      'supportThanks': '후원해 주셔서 감사합니다!',
      'purchaseFailed': '구매를 완료하지 못했어요.',
      'gamePaused': '게임 일시정지',
      'todayDone': '오늘의 도전을 완료했어요',
      'games': '플레이',
      'wins': '완료',
      'best': '최고 기록',
      'average': '평균 시간',
      'streak': '연속 참여',
      'customize': '꾸미기',
      'mistakeLimit': '연습 모드',
      'practiceDesc': '오답으로 게임이 종료되지 않아요',
      'timer': '타이머 표시',
      'duplicates': '같은 숫자 강조',
      'background': '배경 테마',
      'apply': '적용',
    },
    'ja': {
      'appTitle': 'デイリースドク',
      'today': '今日のパズル',
      'dailyTag': '世界共通パズル · UTC',
      'play': 'プレイ',
      'records': '記録',
      'settings': '設定',
      'continue': '続ける',
      'newGame': '新しいゲーム',
      'daily': 'デイリーチャレンジ',
      'difficulty': '難易度',
      'generating': 'パズルを作成中…',
      'easy': '初級',
      'answer': 'ヒント / 答え',
      'autoNotes': '自動メモ',
      'medium': '中級',
      'hard': '上級',
      'expert': '最上級',
      'notes': 'メモ',
      'erase': '消去',
      'undo': '元に戻す',
      'redo': 'やり直す',
      'hint': 'ヒント',
      'pause': '一時停止',
      'resume': '再開',
      'mistakes': 'ミス',
      'hints': 'ヒント',
      'remaining': '残り',
      'gameOver': 'ゲーム終了',
      'completed': 'パズル完成',
      'result': 'ゲーム結果',
      'time': '時間',
      'share': '結果を共有',
      'saved': '進行状況を端末に保存しました',
      'theme': 'テーマ',
      'system': 'システム',
      'light': 'ライト',
      'dark': 'ダーク',
      'language': '言語',
      'systemLanguage': '端末設定',
      'colorMode': '色覚サポート',
      'autoNotesDesc': '候補を自動入力',
      'understood': 'わかりました',
      'newPuzzle': '新しいパズル',
      'resumeQuestion': '保存したゲームを続けますか？',
      'yes': '続ける',
      'no': '新しいゲーム',
      'hintExplanation': 'このマスに入る候補は',
      'hintCells': '確認するマス',
      'hintUnavailable': '対応する論理的な手筋が見つかりません。',
      'hintNakedSingle': '裸のシングル：このマスの候補は一つだけです。',
      'hintHiddenSingle': '隠れシングル：行・列・ブロックでこの数字を置ける場所は一つだけです。',
      'hintLockedCandidates': 'ロック候補：ブロック内の候補が一つの行または列に限定されています。',
      'hintNakedPair': '裸のペア：この二つのマスには同じ二候補だけがあります。',
      'hintHiddenPair': '隠れペア：この二つの数字はこの二マスにしか入りません。',
      'support': '開発者を支援',
      'supportDesc': '任意の一回限りの支援です。ゲーム上の特典はありません。',
      'supportUnavailable': 'ストアの支援商品がまだ設定されていません。',
      'restorePurchases': '購入を復元',
      'supportThanks': 'ご支援ありがとうございます！',
      'purchaseFailed': '購入を完了できませんでした。',
      'gamePaused': '一時停止中',
      'todayDone': '今日のチャレンジ完了',
      'games': 'プレイ',
      'wins': '完了',
      'best': 'ベスト',
      'average': '平均時間',
      'streak': '連続日数',
      'customize': 'カスタマイズ',
      'mistakeLimit': '練習モード',
      'practiceDesc': 'ミス制限なし',
      'timer': 'タイマー表示',
      'duplicates': '同じ数字を強調',
      'background': '背景テーマ',
      'apply': '適用',
    },
    'es': {
      'appTitle': 'Sudoku diario',
      'today': 'Puzzle de hoy',
      'dailyTag': 'MISMO PUZZLE EN TODO EL MUNDO · UTC',
      'play': 'Jugar',
      'records': 'Récords',
      'settings': 'Ajustes',
      'continue': 'Continuar',
      'newGame': 'Nuevo juego',
      'daily': 'Desafío diario',
      'difficulty': 'Dificultad',
      'generating': 'Creando el puzzle…',
      'easy': 'Fácil',
      'answer': 'Pista / respuesta',
      'autoNotes': 'Notas automáticas',
      'medium': 'Medio',
      'hard': 'Difícil',
      'expert': 'Experto',
      'notes': 'Notas',
      'erase': 'Borrar',
      'undo': 'Deshacer',
      'redo': 'Rehacer',
      'hint': 'Pista',
      'pause': 'Pausa',
      'resume': 'Continuar',
      'mistakes': 'Errores',
      'hints': 'Pistas',
      'remaining': 'restantes',
      'gameOver': 'Fin del juego',
      'completed': 'Puzzle completado',
      'result': 'Resultado',
      'time': 'Tiempo',
      'share': 'Compartir resultado',
      'saved': 'Progreso guardado en este dispositivo',
      'theme': 'Tema',
      'system': 'Sistema',
      'light': 'Claro',
      'dark': 'Oscuro',
      'language': 'Idioma',
      'systemLanguage': 'Idioma del dispositivo',
      'colorMode': 'Paleta accesible',
      'autoNotesDesc': 'Rellenar las notas automáticamente',
      'understood': 'Entendido',
      'newPuzzle': 'Nuevo puzzle',
      'resumeQuestion': '¿Continuar la partida guardada?',
      'yes': 'Continuar',
      'no': 'Nuevo juego',
      'hintExplanation': 'Una respuesta válida para esta casilla es',
      'hintCells': 'Casillas para revisar',
      'hintUnavailable': 'No se encontró una técnica lógica disponible.',
      'hintNakedSingle': 'Candidato único: esta casilla solo admite un número.',
      'hintHiddenSingle':
          'Único oculto: este número solo cabe en una posición de la fila, columna o región.',
      'hintLockedCandidates':
          'Candidatos bloqueados: el número queda limitado a una línea dentro de la región.',
      'hintNakedPair':
          'Pareja desnuda: estas dos casillas comparten los mismos dos candidatos.',
      'hintHiddenPair':
          'Pareja oculta: estos dos números solo caben en estas dos casillas.',
      'support': 'Apoya al equipo',
      'supportDesc': 'Aporte opcional de una sola vez, sin ventajas de juego.',
      'supportUnavailable':
          'Los productos de apoyo aún no están configurados en las tiendas.',
      'restorePurchases': 'Restaurar compras',
      'supportThanks': '¡Gracias por tu apoyo!',
      'purchaseFailed': 'No se pudo completar la compra.',
      'gamePaused': 'Juego en pausa',
      'todayDone': 'Desafío diario completado',
      'games': 'Partidas',
      'wins': 'Completados',
      'best': 'Mejor tiempo',
      'average': 'Tiempo medio',
      'streak': 'Racha diaria',
      'customize': 'Personalizar',
      'mistakeLimit': 'Modo práctica',
      'practiceDesc': 'Sin límite de errores',
      'timer': 'Mostrar temporizador',
      'duplicates': 'Resaltar números iguales',
      'background': 'Fondo',
      'apply': 'Aplicar',
    },
    'fr': {
      'appTitle': 'Sudoku quotidien',
      'today': 'Puzzle du jour',
      'dailyTag': 'MÊME GRILLE PARTOUT · UTC',
      'play': 'Jouer',
      'records': 'Statistiques',
      'settings': 'Réglages',
      'continue': 'Continuer',
      'newGame': 'Nouvelle partie',
      'daily': 'Défi quotidien',
      'difficulty': 'Difficulté',
      'generating': 'Création de la grille…',
      'easy': 'Facile',
      'answer': 'Indice / réponse',
      'autoNotes': 'Notes auto',
      'medium': 'Moyen',
      'hard': 'Difficile',
      'expert': 'Expert',
      'notes': 'Notes',
      'erase': 'Effacer',
      'undo': 'Annuler',
      'redo': 'Rétablir',
      'hint': 'Indice',
      'pause': 'Pause',
      'resume': 'Reprendre',
      'mistakes': 'Erreurs',
      'hints': 'Indices',
      'remaining': 'restants',
      'gameOver': 'Partie terminée',
      'completed': 'Grille terminée',
      'result': 'Résultat',
      'time': 'Temps',
      'share': 'Partager le résultat',
      'saved': 'Progression enregistrée sur cet appareil',
      'theme': 'Thème',
      'system': 'Système',
      'light': 'Clair',
      'dark': 'Sombre',
      'language': 'Langue',
      'systemLanguage': 'Langue de l’appareil',
      'colorMode': 'Palette accessible',
      'autoNotesDesc': 'Remplir les notes automatiquement',
      'understood': 'Compris',
      'newPuzzle': 'Nouvelle grille',
      'resumeQuestion': 'Reprendre la partie enregistrée ?',
      'yes': 'Continuer',
      'no': 'Nouvelle partie',
      'hintExplanation': 'Une réponse possible pour cette case est',
      'hintCells': 'Cases à examiner',
      'hintUnavailable':
          'Aucune déduction logique prise en charge n’a été trouvée.',
      'hintNakedSingle':
          'Candidat unique : une seule valeur convient à cette case.',
      'hintHiddenSingle':
          'Unique caché : ce chiffre ne peut aller qu’à une place de la ligne, colonne ou région.',
      'hintLockedCandidates':
          'Candidats verrouillés : ce chiffre est limité à une ligne de la région.',
      'hintNakedPair':
          'Paire nue : ces deux cases partagent les mêmes deux candidats.',
      'hintHiddenPair':
          'Paire cachée : ces deux chiffres ne peuvent aller que dans ces deux cases.',
      'support': 'Soutenir l’équipe',
      'supportDesc': 'Contribution facultative unique, sans avantage de jeu.',
      'supportUnavailable':
          'Les produits de soutien ne sont pas encore disponibles.',
      'supportThanks': 'Merci pour votre soutien !',
      'purchaseFailed': 'L’achat n’a pas pu aboutir.',
      'restorePurchases': 'Restaurer les achats',
      'gamePaused': 'Partie en pause',
      'todayDone': 'Défi du jour terminé',
      'games': 'Parties',
      'wins': 'Terminées',
      'best': 'Meilleur temps',
      'average': 'Temps moyen',
      'streak': 'Série quotidienne',
      'customize': 'Personnaliser',
      'mistakeLimit': 'Mode entraînement',
      'practiceDesc': 'Sans limite d’erreurs',
      'timer': 'Afficher le chrono',
      'duplicates': 'Surligner les mêmes chiffres',
      'background': 'Fond',
      'apply': 'Appliquer',
    },
    'de': {
      'appTitle': 'Tägliches Sudoku',
      'today': 'Heutiges Rätsel',
      'dailyTag': 'WELTWEIT GLEICHES RÄTSEL · UTC',
      'play': 'Spielen',
      'records': 'Statistik',
      'settings': 'Einstellungen',
      'continue': 'Fortsetzen',
      'newGame': 'Neues Spiel',
      'daily': 'Tägliche Herausforderung',
      'difficulty': 'Schwierigkeit',
      'generating': 'Rätsel wird erstellt…',
      'easy': 'Einfach',
      'answer': 'Tipp / Lösung',
      'autoNotes': 'Auto-Notizen',
      'medium': 'Mittel',
      'hard': 'Schwer',
      'expert': 'Experte',
      'notes': 'Notizen',
      'erase': 'Löschen',
      'undo': 'Rückgängig',
      'redo': 'Wiederholen',
      'hint': 'Tipp',
      'pause': 'Pause',
      'resume': 'Fortsetzen',
      'mistakes': 'Fehler',
      'hints': 'Tipps',
      'remaining': 'übrig',
      'gameOver': 'Spiel vorbei',
      'completed': 'Rätsel gelöst',
      'result': 'Ergebnis',
      'time': 'Zeit',
      'share': 'Ergebnis teilen',
      'saved': 'Fortschritt auf diesem Gerät gespeichert',
      'theme': 'Design',
      'system': 'System',
      'light': 'Hell',
      'dark': 'Dunkel',
      'language': 'Sprache',
      'systemLanguage': 'Gerätesprache',
      'colorMode': 'Barrierefreie Farben',
      'autoNotesDesc': 'Kandidaten automatisch eintragen',
      'understood': 'Verstanden',
      'newPuzzle': 'Neues Rätsel',
      'resumeQuestion': 'Gespeichertes Spiel fortsetzen?',
      'yes': 'Fortsetzen',
      'no': 'Neues Spiel',
      'hintExplanation': 'Eine gültige Zahl für dieses Feld ist',
      'hintCells': 'Zu prüfende Felder',
      'hintUnavailable': 'Es wurde kein unterstützter logischer Zug gefunden.',
      'hintNakedSingle':
          'Einzelkandidat: Für dieses Feld bleibt nur eine Zahl.',
      'hintHiddenSingle':
          'Verborgener Einzelkandidat: Diese Zahl passt in der Zeile, Spalte oder Box nur an eine Stelle.',
      'hintLockedCandidates':
          'Gesperrte Kandidaten: Diese Zahl ist in der Box auf eine Linie beschränkt.',
      'hintNakedPair':
          'Offenes Paar: Diese beiden Felder teilen dieselben zwei Kandidaten.',
      'hintHiddenPair':
          'Verstecktes Paar: Diese beiden Zahlen passen nur in diese zwei Felder.',
      'support': 'Entwickler unterstützen',
      'supportDesc': 'Freiwilliger einmaliger Beitrag ohne Spielvorteile.',
      'supportUnavailable': 'Unterstützungsprodukte sind noch nicht verfügbar.',
      'supportThanks': 'Vielen Dank für deine Unterstützung!',
      'purchaseFailed': 'Der Kauf konnte nicht abgeschlossen werden.',
      'restorePurchases': 'Käufe wiederherstellen',
      'gamePaused': 'Spiel pausiert',
      'todayDone': 'Tägliche Herausforderung abgeschlossen',
      'games': 'Spiele',
      'wins': 'Gelöst',
      'best': 'Bestzeit',
      'average': 'Durchschnittszeit',
      'streak': 'Tägliche Serie',
      'customize': 'Anpassen',
      'mistakeLimit': 'Übungsmodus',
      'practiceDesc': 'Keine Fehlerbegrenzung',
      'timer': 'Timer anzeigen',
      'duplicates': 'Gleiche Zahlen hervorheben',
      'background': 'Hintergrund',
      'apply': 'Anwenden',
    },
    'pt_BR': {
      'appTitle': 'Sudoku diário',
      'today': 'Desafio de hoje',
      'dailyTag': 'MESMO DESAFIO NO MUNDO TODO · UTC',
      'play': 'Jogar',
      'records': 'Estatísticas',
      'settings': 'Configurações',
      'continue': 'Continuar',
      'newGame': 'Novo jogo',
      'daily': 'Desafio diário',
      'difficulty': 'Dificuldade',
      'generating': 'Criando o desafio…',
      'easy': 'Fácil',
      'answer': 'Dica / resposta',
      'autoNotes': 'Notas automáticas',
      'medium': 'Médio',
      'hard': 'Difícil',
      'expert': 'Especialista',
      'notes': 'Notas',
      'erase': 'Apagar',
      'undo': 'Desfazer',
      'redo': 'Refazer',
      'hint': 'Dica',
      'pause': 'Pausar',
      'resume': 'Continuar',
      'mistakes': 'Erros',
      'hints': 'Dicas',
      'remaining': 'restantes',
      'gameOver': 'Fim de jogo',
      'completed': 'Desafio concluído',
      'result': 'Resultado',
      'time': 'Tempo',
      'share': 'Compartilhar resultado',
      'saved': 'Progresso salvo neste dispositivo',
      'theme': 'Tema',
      'system': 'Sistema',
      'light': 'Claro',
      'dark': 'Escuro',
      'language': 'Idioma',
      'systemLanguage': 'Idioma do dispositivo',
      'colorMode': 'Paleta acessível',
      'autoNotesDesc': 'Preencher candidatos automaticamente',
      'understood': 'Entendi',
      'newPuzzle': 'Novo desafio',
      'resumeQuestion': 'Continuar o jogo salvo?',
      'yes': 'Continuar',
      'no': 'Novo jogo',
      'hintExplanation': 'Uma resposta válida para esta célula é',
      'hintCells': 'Casas para analisar',
      'hintUnavailable': 'Nenhuma jogada lógica disponível foi encontrada.',
      'hintNakedSingle':
          'Candidato único: só resta um número possível nesta casa.',
      'hintHiddenSingle':
          'Único oculto: este número só cabe em uma posição da linha, coluna ou região.',
      'hintLockedCandidates':
          'Candidatos bloqueados: este número está restrito a uma linha da região.',
      'hintNakedPair':
          'Par aberto: estas duas casas compartilham os mesmos dois candidatos.',
      'hintHiddenPair':
          'Par oculto: estes dois números só podem ocupar estas duas casas.',
      'support': 'Apoie a equipe',
      'supportDesc': 'Contribuição opcional única, sem vantagem no jogo.',
      'supportUnavailable': 'Os produtos de apoio ainda não estão disponíveis.',
      'supportThanks': 'Agradecemos seu apoio!',
      'purchaseFailed': 'Não foi possível concluir a compra.',
      'restorePurchases': 'Restaurar compras',
      'gamePaused': 'Jogo pausado',
      'todayDone': 'Desafio diário concluído',
      'games': 'Jogos',
      'wins': 'Concluídos',
      'best': 'Melhor tempo',
      'average': 'Tempo médio',
      'streak': 'Sequência diária',
      'customize': 'Personalizar',
      'mistakeLimit': 'Modo treino',
      'practiceDesc': 'Sem limite de erros',
      'timer': 'Mostrar cronômetro',
      'duplicates': 'Destacar números iguais',
      'background': 'Plano de fundo',
      'apply': 'Aplicar',
    },
    'zh_CN': {
      'appTitle': '每日数独',
      'today': '今日谜题',
      'dailyTag': '全球同题 · UTC',
      'play': '开始',
      'records': '记录',
      'settings': '设置',
      'continue': '继续',
      'newGame': '新游戏',
      'daily': '每日挑战',
      'difficulty': '难度',
      'generating': '正在生成谜题…',
      'easy': '简单',
      'answer': '提示 / 答案',
      'autoNotes': '自动笔记',
      'medium': '中等',
      'hard': '困难',
      'expert': '专家',
      'notes': '笔记',
      'erase': '擦除',
      'undo': '撤销',
      'redo': '重做',
      'hint': '提示',
      'pause': '暂停',
      'resume': '继续',
      'mistakes': '错误',
      'hints': '提示',
      'remaining': '剩余',
      'gameOver': '游戏结束',
      'completed': '谜题完成',
      'result': '游戏结果',
      'time': '用时',
      'share': '分享结果',
      'saved': '进度已保存在此设备',
      'theme': '主题',
      'system': '跟随系统',
      'light': '浅色',
      'dark': '深色',
      'language': '语言',
      'systemLanguage': '设备语言',
      'colorMode': '色觉友好配色',
      'autoNotesDesc': '自动填入候选数字',
      'understood': '知道了',
      'newPuzzle': '新谜题',
      'resumeQuestion': '继续已保存的游戏吗？',
      'yes': '继续',
      'no': '新游戏',
      'hintExplanation': '此格的一个正确答案是',
      'hintCells': '需要检查的格子',
      'hintUnavailable': '目前找不到支持的逻辑解法。',
      'hintNakedSingle': '裸单数：此格只剩一个候选数字。',
      'hintHiddenSingle': '隐性单数：该数字在行、列或宫中只有一个位置可填。',
      'hintLockedCandidates': '锁定候选数：该数字在宫内被限制在同一行或列。',
      'hintNakedPair': '裸对：这两个格子拥有相同的两个候选数。',
      'hintHiddenPair': '隐性数对：这两个数字只能填入这两个格子。',
      'support': '支持开发者',
      'supportDesc': '可选的一次性支持，不提供游戏优势。',
      'supportUnavailable': '商店暂未提供支持商品。',
      'supportThanks': '感谢您的支持！',
      'purchaseFailed': '无法完成购买。',
      'restorePurchases': '恢复购买',
      'gamePaused': '游戏已暂停',
      'todayDone': '每日挑战已完成',
      'games': '游戏',
      'wins': '完成',
      'best': '最佳用时',
      'average': '平均用时',
      'streak': '连续挑战',
      'customize': '自定义',
      'mistakeLimit': '练习模式',
      'practiceDesc': '不限制错误次数',
      'timer': '显示计时器',
      'duplicates': '突出相同数字',
      'background': '背景主题',
      'apply': '应用',
    },
    'zh_TW': {
      'appTitle': '每日數獨',
      'today': '今日謎題',
      'dailyTag': '全球同題 · UTC',
      'play': '開始',
      'records': '紀錄',
      'settings': '設定',
      'continue': '繼續',
      'newGame': '新遊戲',
      'daily': '每日挑戰',
      'difficulty': '難度',
      'generating': '正在產生謎題…',
      'easy': '簡單',
      'answer': '提示 / 答案',
      'autoNotes': '自動筆記',
      'medium': '中等',
      'hard': '困難',
      'expert': '專家',
      'notes': '筆記',
      'erase': '清除',
      'undo': '復原',
      'redo': '重做',
      'hint': '提示',
      'pause': '暫停',
      'resume': '繼續',
      'mistakes': '錯誤',
      'hints': '提示',
      'remaining': '剩餘',
      'gameOver': '遊戲結束',
      'completed': '謎題完成',
      'result': '遊戲結果',
      'time': '時間',
      'share': '分享結果',
      'saved': '進度已儲存在此裝置',
      'theme': '主題',
      'system': '跟隨系統',
      'light': '淺色',
      'dark': '深色',
      'language': '語言',
      'systemLanguage': '裝置語言',
      'colorMode': '色覺友善配色',
      'autoNotesDesc': '自動填入候選數字',
      'understood': '知道了',
      'newPuzzle': '新謎題',
      'resumeQuestion': '繼續已儲存的遊戲嗎？',
      'yes': '繼續',
      'no': '新遊戲',
      'hintExplanation': '此格的一個正確答案是',
      'hintCells': '需要檢查的格子',
      'hintUnavailable': '目前找不到支援的邏輯解法。',
      'hintNakedSingle': '裸單數：此格只剩一個候選數字。',
      'hintHiddenSingle': '隱性單數：該數字在行、列或宮中只有一個位置可填。',
      'hintLockedCandidates': '鎖定候選數：該數字在宮內被限制在同一行或列。',
      'hintNakedPair': '裸對：這兩格擁有相同的兩個候選數。',
      'hintHiddenPair': '隱性數對：這兩個數字只能填入這兩格。',
      'support': '支持開發者',
      'supportDesc': '可選的一次性支持，不提供遊戲優勢。',
      'supportUnavailable': '商店尚未提供支持商品。',
      'supportThanks': '感謝您的支持！',
      'purchaseFailed': '無法完成購買。',
      'restorePurchases': '回復購買',
      'gamePaused': '遊戲已暫停',
      'todayDone': '每日挑戰已完成',
      'games': '遊戲',
      'wins': '完成',
      'best': '最佳時間',
      'average': '平均時間',
      'streak': '連續挑戰',
      'customize': '自訂',
      'mistakeLimit': '練習模式',
      'practiceDesc': '不限制錯誤次數',
      'timer': '顯示計時器',
      'duplicates': '強調相同數字',
      'background': '背景主題',
      'apply': '套用',
    },
  };
  @override
  Map<String, Map<String, String>> get keys => {
    for (final entry in _all.entries)
      entry.key: {
        for (final item in _all['en']!.entries)
          item.key: entry.value[item.key] ?? item.value,
      },
  };
}

class AppShell extends StatefulWidget {
  const AppShell({required this.onTheme, required this.onLocale, super.key});
  final ValueChanged<ThemeMode> onTheme;
  final ValueChanged<String> onLocale;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  final LocalStore store = Get.find();
  final SupportService supportService = Get.find();
  GameState? game;
  bool loading = true,
      generating = false,
      noteMode = false,
      practice = false,
      autoNotes = true,
      highlight = true,
      showTimer = true,
      colorFriendly = false,
      paused = false;
  int selected = 40, tab = 0;
  Timer? timer;
  String language = 'system';
  ThemeMode selectedTheme = ThemeMode.system;
  Color boardTint = const Color(0xfff5f7f3);
  final Set<int> hintedCells = {};
  List<Map<String, dynamic>> records = [];
  final undo = <Map<String, Object?>>[], redo = <Map<String, Object?>>[];
  static const _clues = {
    Difficulty.easy: 42,
    Difficulty.medium: 36,
    Difficulty.hard: 31,
    Difficulty.expert: 27,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restore();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && game != null && !paused && game!.status == 'playing') {
        game!.elapsedSeconds++;
        if (game!.elapsedSeconds % 5 == 0) _save();
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _save();
  }

  Future<void> _restore() async {
    game = await store.loadGame();
    if (game != null) {
      undo.addAll(game!.undoStack.map((e) => Map<String, Object?>.from(e)));
      redo.addAll(game!.redoStack.map((e) => Map<String, Object?>.from(e)));
    }
    records = await store.loadRecords();
    final prefs = await Get.find<LocalStore>().loadSettings();
    if (prefs != null) {
      final mode = prefs['theme'] as String? ?? 'system';
      selectedTheme = ThemeMode.values.byName(mode);
      widget.onTheme(selectedTheme);
      language = prefs['language'] as String? ?? 'system';
      widget.onLocale(language);
      autoNotes = prefs['autoNotes'] as bool? ?? true;
      highlight = prefs['highlight'] as bool? ?? true;
      showTimer = prefs['showTimer'] as bool? ?? true;
      practice = prefs['practice'] as bool? ?? false;
      colorFriendly = prefs['colorFriendly'] as bool? ?? false;
      boardTint = Color(prefs['boardTint'] as int? ?? 0xfff5f7f3);
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _save() async {
    if (game != null) await store.saveGame(game!);
    await store.saveSettings({
      'theme': selectedTheme.name,
      'language': language,
      'autoNotes': autoNotes,
      'highlight': highlight,
      'showTimer': showTimer,
      'practice': practice,
      'colorFriendly': colorFriendly,
      'boardTint': boardTint.toARGB32(),
    });
  }

  Future<void> _newGame(Difficulty difficulty, {int? seed}) async {
    final actualSeed = seed ?? DateTime.now().microsecondsSinceEpoch;
    setState(() => generating = true);
    final generated = await compute(_generatePuzzleInBackground, {
      'seed': actualSeed,
      'clues': _clues[difficulty]!,
    });
    final puzzle = List<int>.from(generated['puzzle'] as List);
    final solution = List<int>.from(generated['solution'] as List);
    game = GameState(
      puzzle: puzzle,
      solution: solution,
      board: [...puzzle],
      notes: List.generate(81, (_) => <int>[]),
      difficulty: difficulty,
      mistakes: 0,
      hints: 0,
      elapsedSeconds: 0,
      logicScore: generated['logicScore'] as int,
      undoStack: [],
      redoStack: [],
      actionHistory: [],
      status: 'playing',
      startedAt: DateTime.now().toUtc(),
    );
    undo.clear();
    redo.clear();
    undo.addAll(game!.undoStack.map((e) => Map<String, Object?>.from(e)));
    redo.addAll(game!.redoStack.map((e) => Map<String, Object?>.from(e)));
    paused = false;
    selected = puzzle.indexWhere((v) => v == 0);
    await _save();
    setState(() {
      tab = 0;
      generating = false;
    });
  }

  String _difficultyLabel(Difficulty difficulty) =>
      difficulty.translationKey.tr;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      body: SafeArea(
        child: tab == 0
            ? _home()
            : tab == 1
            ? _history()
            : _settings(),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (v) => setState(() => tab = v),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.grid_3x3),
            label: 'play'.tr,
          ),
          NavigationDestination(
            icon: const Icon(Icons.insights),
            label: 'records'.tr,
          ),
          NavigationDestination(
            icon: const Icon(Icons.tune),
            label: 'settings'.tr,
          ),
        ],
      ),
    );
  }

  Widget _home() {
    if (generating) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text('generating'.tr),
          ],
        ),
      );
    }
    if (game == null) return _welcome();
    if (game!.status == 'over' || game!.status == 'complete') return _result();
    return Column(
      children: [
        _topBar(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 3),
          child: Row(
            children: [
              Text(
                _difficultyLabel(game!.difficulty),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              if (showTimer)
                Text(
                  _time(game!.elapsedSeconds),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              const SizedBox(width: 14),
              Text(
                '${'mistakes'.tr} ${game!.mistakes}/${practice ? '∞' : '3'}',
                style: TextStyle(
                  color: game!.mistakes >= 2 ? Colors.red : null,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '${'hints'.tr} ${game!.hints}/2',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final max = constraints.maxWidth - 24;
              final side = max < constraints.maxHeight
                  ? max
                  : constraints.maxHeight - 4;
              return Center(
                child: SizedBox(width: side, height: side, child: _board()),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 3, 14, 1),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _toolButton(
                redo.isNotEmpty ? Icons.redo_rounded : Icons.undo_rounded,
                redo.isNotEmpty ? 'redo'.tr : 'undo'.tr,
                false,
                redo.isNotEmpty ? _redo : _undo,
              ),
              _toolButton(Icons.backspace_outlined, 'erase'.tr, false, _erase),
              _toolButton(
                Icons.edit_note_rounded,
                'notes'.tr,
                noteMode,
                () => setState(() => noteMode = !noteMode),
              ),
              _toolButton(
                Icons.auto_awesome,
                'autoNotes'.tr,
                autoNotes,
                _toggleAutoNotes,
              ),
              _toolButton(Icons.lightbulb_outline, 'answer'.tr, false, _hint),
            ],
          ),
        ),
        _numberPad(),
        _digitCounts(),
        const SizedBox(height: 8),
        const _AdBannerPlaceholder(),
      ],
    );
  }

  Widget _welcome() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.grid_3x3,
            size: 62,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 12),
          Text(
            'appTitle'.tr,
            style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text('dailyTag'.tr, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 24),
          if (records.isNotEmpty)
            FilledButton.icon(
              onPressed: () async {
                game = await store.loadGame();
                if (mounted) setState(() {});
              },
              icon: const Icon(Icons.play_arrow),
              label: Text('continue'.tr),
            ),
          const SizedBox(height: 8),
          Text('difficulty'.tr),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: Difficulty.values.reversed
                .map(
                  (d) => FilledButton.tonal(
                    onPressed: () => _newGame(d),
                    child: Text(_difficultyLabel(d)),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () {
              final day = DateTime.now().toUtc();
              final seed = day.year * 10000 + day.month * 100 + day.day;
              _newGame(Difficulty.medium, seed: seed);
            },
            icon: const Icon(Icons.today),
            label: Text('daily'.tr),
          ),
        ],
      ),
    ),
  );

  Widget _topBar() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 3),
    child: Row(
      children: [
        IconButton(
          onPressed: () => setState(() => tab = 0),
          icon: const Icon(Icons.grid_3x3),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'today'.tr,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              Text(
                'dailyTag'.tr,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: _pause,
          icon: Icon(paused ? Icons.play_arrow : Icons.pause_circle_outline),
          tooltip: paused ? 'resume'.tr : 'pause'.tr,
        ),
        PopupMenuButton<Difficulty>(
          onSelected: (d) => _confirmNew(d),
          itemBuilder: (_) => Difficulty.values.reversed
              .map(
                (d) =>
                    PopupMenuItem(value: d, child: Text(_difficultyLabel(d))),
              )
              .toList(),
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    ),
  );

  Widget _board() => Container(
    decoration: BoxDecoration(
      color: Get.isDarkMode ? const Color(0xff151a22) : boardTint,
      border: Border.all(
        color: Theme.of(context).colorScheme.primary,
        width: 2,
      ),
      borderRadius: BorderRadius.circular(5),
    ),
    child: GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 81,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 9,
      ),
      itemBuilder: (_, i) {
        final row = i ~/ 9,
            col = i % 9,
            value = game!.board[i],
            selectedValue = game!.board[selected];
        final related =
            row == selected ~/ 9 ||
            col == selected % 9 ||
            row ~/ 3 == selected ~/ 9 ~/ 3 && col ~/ 3 == selected % 9 ~/ 3;
        final same = highlight && value != 0 && value == selectedValue;
        final invalid = value != 0 && value != game!.solution[i];
        final bg = hintedCells.contains(i)
            ? (Get.isDarkMode
                  ? const Color(0xff65501c)
                  : const Color(0xffffedb5))
            : i == selected
            ? colorFriendly
                  ? (Get.isDarkMode
                        ? const Color(0xff174a78)
                        : const Color(0xffc8e1ff))
                  : (Get.isDarkMode
                        ? const Color(0xff285c45)
                        : const Color(0xffb5e3c4))
            : same
            ? colorFriendly
                  ? (Get.isDarkMode
                        ? const Color(0xff5b4c20)
                        : const Color(0xffffe7a3))
                  : (Get.isDarkMode
                        ? const Color(0xff263b31)
                        : const Color(0xffcbe9d4))
            : related
            ? (Get.isDarkMode
                  ? const Color(0xff202630)
                  : const Color(0xffe9eef4))
            : Colors.transparent;
        final notes = game!.notes[i];
        return GestureDetector(
          onTap: () => setState(() {
            selected = i;
            hintedCells.clear();
          }),
          child: Container(
            decoration: BoxDecoration(
              color: bg,
              border: Border(
                top: BorderSide(
                  color: i == selected
                      ? (Get.isDarkMode
                            ? const Color(0xffa9d9ff)
                            : const Color(0xff255f95))
                      : Colors.transparent,
                  width: i == selected ? 1.3 : 0,
                ),
                left: BorderSide(
                  color: i == selected
                      ? (Get.isDarkMode
                            ? const Color(0xffa9d9ff)
                            : const Color(0xff255f95))
                      : Colors.transparent,
                  width: i == selected ? 1.3 : 0,
                ),
                right: BorderSide(
                  color: Get.isDarkMode
                      ? (col == 2 || col == 5
                            ? const Color(0xff8b98a8)
                            : const Color(0xff343b46))
                      : (col == 2 || col == 5
                            ? const Color(0xff697788)
                            : const Color(0xffcbd2da)),
                  width: col == 2 || col == 5 ? 1.6 : .7,
                ),
                bottom: BorderSide(
                  color: Get.isDarkMode
                      ? (row == 2 || row == 5
                            ? const Color(0xff8b98a8)
                            : const Color(0xff343b46))
                      : (row == 2 || row == 5
                            ? const Color(0xff697788)
                            : const Color(0xffcbd2da)),
                  width: row == 2 || row == 5 ? 1.6 : .7,
                ),
              ),
            ),
            child: Center(
              child: value == 0
                  ? _notesGrid(notes)
                  : Text(
                      '$value',
                      style: TextStyle(
                        fontSize: sideFont(context),
                        fontWeight: game!.puzzle[i] != 0
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: invalid
                            ? (Get.isDarkMode
                                  ? const Color(0xffff7777)
                                  : const Color(0xffbd2635))
                            : game!.puzzle[i] != 0
                            ? (Get.isDarkMode
                                  ? const Color(0xfff3f5f8)
                                  : const Color(0xff26303d))
                            : (Get.isDarkMode
                                  ? const Color(0xff8bdcad)
                                  : const Color(0xff236448)),
                        decoration: invalid ? TextDecoration.underline : null,
                      ),
                    ),
            ),
          ),
        );
      },
    ),
  );

  double sideFont(BuildContext context) =>
      (MediaQuery.sizeOf(context).width / 18).clamp(16, 24);
  Widget _notesGrid(List<int> values) => GridView.count(
    crossAxisCount: 3,
    physics: const NeverScrollableScrollPhysics(),
    children: List.generate(
      9,
      (i) => Center(
        child: Text(
          values.contains(i + 1) ? '${i + 1}' : '',
          style: TextStyle(
            fontSize: 9,
            color: Theme.of(context).colorScheme.secondary,
          ),
        ),
      ),
    ),
  );
  Widget _digitCounts() => Padding(
    padding: const EdgeInsets.fromLTRB(14, 0, 14, 5),
    child: Row(
      children: List.generate(9, (i) {
        final n = i + 1, count = game!.board.where((v) => v == n).length;
        final active = game!.board[selected] == n;
        return Expanded(
          child: InkWell(
            onTap: count == 9
                ? null
                : () => setState(
                    () => selected = game!.board
                        .indexWhere((v) => v == n)
                        .clamp(0, 80),
                  ),
            child: Container(
              height: 30,
              decoration: BoxDecoration(
                color: active
                    ? Theme.of(context).colorScheme.primaryContainer
                    : null,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '$n',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: active
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                  ),
                  Text(
                    '${9 - count}',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: Get.isDarkMode
                          ? const Color(0xffb7c0cc)
                          : const Color(0xff5d6978),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    ),
  );
  Widget _toolButton(
    IconData icon,
    String label,
    bool active,
    VoidCallback onTap,
  ) => Expanded(
    child: Material(
      color: active
          ? (Get.isDarkMode ? const Color(0xff284a39) : const Color(0xffe1f1e6))
          : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 21,
                color: active
                    ? (Get.isDarkMode
                          ? const Color(0xff91e1b1)
                          : const Color(0xff236448))
                    : null,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Future<void> _toggleAutoNotes() async {
    setState(() {
      autoNotes = !autoNotes;
      if (autoNotes) {
        for (var i = 0; i < 81; i++) {
          if (game!.board[i] == 0) {
            game!.notes[i] = SudokuEngine.candidates(game!.board, i).toList()
              ..sort();
          }
        }
      } else {
        for (var i = 0; i < 81; i++) {
          if (game!.puzzle[i] == 0 && game!.board[i] == 0) {
            game!.notes[i].clear();
          }
        }
      }
    });
    await _save();
  }

  Widget _numberPad() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 13),
    child: Row(
      children: List.generate(
        9,
        (i) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: FilledButton.tonal(
              onPressed: game!.board.where((v) => v == i + 1).length == 9
                  ? null
                  : () => _input(i + 1),
              style: FilledButton.styleFrom(
                backgroundColor: Get.isDarkMode
                    ? const Color(0xff242b36)
                    : const Color(0xffe8edf2),
                foregroundColor: Get.isDarkMode
                    ? const Color(0xfff2f5f8)
                    : const Color(0xff26303d),
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                '${i + 1}',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> _input(int number) async {
    if (paused || game!.status != 'playing' || game!.puzzle[selected] != 0) {
      return;
    }
    _snapshot(index: selected, value: number, note: noteMode);
    game!.actionHistory.add({
      'type': noteMode ? 'note' : 'entry',
      'index': selected,
      'value': number,
      'at': DateTime.now().toUtc().toIso8601String(),
    });
    if (noteMode) {
      final list = game!.notes[selected];
      if (list.contains(number)) {
        list.remove(number);
      } else {
        list.add(number);
      }
      list.sort();
    } else {
      game!.board[selected] = number;
      if (number != game!.solution[selected]) {
        game!.mistakes++;
        HapticFeedback.lightImpact();
      } else if (autoNotes) {
        for (var i = 0; i < 81; i++) {
          game!.notes[i].remove(number);
        }
      }
      if (!practice && game!.mistakes >= 3) {
        game!.status = 'over';
        await _finish(false);
      } else if (SudokuEngine.isComplete(game!.board)) {
        game!.status = 'complete';
        await _finish(true);
      }
    }
    await _save();
    if (mounted) setState(() {});
  }

  void _snapshot({int? index, int? value, bool note = false}) {
    final snapshot = _captureSnapshot();
    game!.undoStack.add(snapshot);
    game!.redoStack.clear();
    undo.add(snapshot);
  }

  Map<String, Object?> _captureSnapshot() => {
    'board': [...game!.board],
    'notes': game!.notes.map((n) => [...n]).toList(),
    'mistakes': game!.mistakes,
    'hints': game!.hints,
    'selected': selected,
    'noteMode': noteMode,
    'actionHistory': game!.actionHistory
        .map((entry) => Map<String, Object?>.from(entry))
        .toList(),
  };

  void _restoreSnapshot(Map<String, Object?> snapshot) {
    game!.board = List<int>.from(snapshot['board'] as List);
    game!.notes = (snapshot['notes'] as List)
        .map((n) => List<int>.from(n))
        .toList();
    game!.mistakes = snapshot['mistakes'] as int;
    game!.hints = snapshot['hints'] as int;
    selected = snapshot['selected'] as int;
    noteMode = snapshot['noteMode'] as bool;
    game!.actionHistory = (snapshot['actionHistory'] as List? ?? const [])
        .map((entry) => Map<String, Object?>.from(entry as Map))
        .toList();
  }

  Future<void> _erase() async {
    if (game!.puzzle[selected] != 0) return;
    _snapshot(index: selected, note: noteMode);
    game!.actionHistory.add({
      'type': 'erase',
      'index': selected,
      'at': DateTime.now().toUtc().toIso8601String(),
    });
    game!.board[selected] = 0;
    game!.notes[selected].clear();
    await _save();
    setState(() {});
  }

  Future<void> _undo() async {
    if (undo.isEmpty) return;
    final state = undo.removeLast();
    redo.add(_captureSnapshot());
    _restoreSnapshot(state);
    game!.redoStack = redo.map((e) => Map<String, Object?>.from(e)).toList();
    game!.undoStack = undo.map((e) => Map<String, Object?>.from(e)).toList();
    await _save();
    setState(() {});
  }

  Future<void> _redo() async {
    if (redo.isEmpty) return;
    final state = redo.removeLast();
    undo.add(_captureSnapshot());
    _restoreSnapshot(state);
    game!.undoStack = undo.map((e) => Map<String, Object?>.from(e)).toList();
    game!.redoStack = redo.map((e) => Map<String, Object?>.from(e)).toList();
    await _save();
    setState(() {});
  }

  Future<void> _hint() async {
    if (game!.hints >= 2) {
      Get.snackbar(
        'hint'.tr,
        '${'hints'.tr} 2 ${'remaining'.tr}',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    final hint = SudokuEngine.findHint(game!.board);
    if (hint == null) {
      Get.snackbar(
        'hint'.tr,
        'hintUnavailable'.tr,
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    final cells = hint.cells;
    final value = hint.value;
    final isPlacement =
        hint.technique == HintTechnique.nakedSingle ||
        hint.technique == HintTechnique.hiddenSingle;
    final accepted = await Get.dialog<bool>(
      AlertDialog(
        title: Text('hint'.tr),
        content: Text(
          '${hint.explanationKey.tr}\n${'hintCells'.tr}: ${cells.map((i) => 'R${i ~/ 9 + 1}C${i % 9 + 1}').join(', ')}${isPlacement ? '\n${'hintExplanation'.tr} $value' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: Text('no'.tr),
          ),
          FilledButton(
            onPressed: () => Get.back(result: true),
            child: Text(isPlacement ? 'apply'.tr : 'understood'.tr),
          ),
        ],
      ),
    );
    if (accepted != true) return;
    final target = cells.first;
    _snapshot(index: target, value: isPlacement ? value : null);
    game!.hints++;
    game!.actionHistory.add({
      'type': 'hint',
      'technique': hint.technique.name,
      'cells': cells,
      'value': value,
      'at': DateTime.now().toUtc().toIso8601String(),
    });
    if (isPlacement) {
      selected = target;
      game!.board[target] = value;
      if (autoNotes) {
        for (var i = 0; i < 81; i++) {
          game!.notes[i].remove(value);
        }
      }
      if (SudokuEngine.isComplete(game!.board)) {
        game!.status = 'complete';
        await _finish(true);
      }
    } else {
      hintedCells
        ..clear()
        ..addAll(cells);
    }
    await _save();
    if (mounted) setState(() {});
  }

  Future<void> _pause() async {
    paused = !paused;
    await _save();
    setState(() {});
    if (paused) {
      await Get.dialog(
        AlertDialog(
          title: Text('gamePaused'.tr),
          content: Text('resume'.tr),
          actions: [
            FilledButton(onPressed: () => Get.back(), child: Text('resume'.tr)),
          ],
        ),
      );
    }
  }

  Future<void> _confirmNew(Difficulty d) async {
    if (game == null) {
      _newGame(d);
      return;
    }
    final yes = await Get.dialog<bool>(
      AlertDialog(
        title: Text('newGame'.tr),
        content: Text('resumeQuestion'.tr),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: Text('no'.tr),
          ),
          FilledButton(
            onPressed: () => Get.back(result: true),
            child: Text('newGame'.tr),
          ),
        ],
      ),
    );
    if (yes == true) _newGame(d);
  }

  Future<void> _finish(bool won) async {
    timer?.cancel();
    await store.saveRecord({
      'won': won,
      'difficulty': game!.difficulty.name,
      'seconds': game!.elapsedSeconds,
      'logicScore': game!.logicScore,
      'mistakes': game!.mistakes,
      'hints': game!.hints,
      'date': DateTime.now().toUtc().toIso8601String(),
    });
    records = await store.loadRecords();
    await store.clearGame();
  }

  Widget _result() => Center(
    child: Padding(
      padding: const EdgeInsets.all(25),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            game!.status == 'complete'
                ? Icons.emoji_events
                : Icons.sentiment_dissatisfied,
            size: 70,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 12),
          Text(
            game!.status == 'complete' ? 'completed'.tr : 'gameOver'.tr,
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
          ),
          Text(
            '${_difficultyLabel(game!.difficulty)} · ${_time(game!.elapsedSeconds)}',
          ),
          Text(
            '${'mistakes'.tr}: ${game!.mistakes}   ${'hints'.tr}: ${game!.hints}',
          ),
          const SizedBox(height: 22),
          FilledButton.icon(
            onPressed: _shareResult,
            icon: const Icon(Icons.share),
            label: Text('share'.tr),
          ),
          const SizedBox(height: 8),
          FilledButton.tonal(
            onPressed: () => _newGame(game!.difficulty),
            child: Text('newGame'.tr),
          ),
          TextButton(
            onPressed: () => setState(() => tab = 1),
            child: Text('records'.tr),
          ),
        ],
      ),
    ),
  );
  Future<void> _shareResult() async {
    final text =
        '${'appTitle'.tr} · ${_difficultyLabel(game!.difficulty)}\n${'time'.tr}: ${_time(game!.elapsedSeconds)}\n${'mistakes'.tr}: ${game!.mistakes} · ${'hints'.tr}: ${game!.hints}\n#DailySudoku';
    await SharePlus.instance.share(ShareParams(text: text));
  }

  Widget _history() => FutureBuilder<List<Map<String, dynamic>>>(
    future: store.loadRecords(),
    builder: (context, snapshot) {
      final items = snapshot.data ?? records;
      final wins = items.where((e) => e['won'] == true).length;
      final best = items
          .where((e) => e['won'] == true)
          .map((e) => e['seconds'] as int)
          .fold<int?>(null, (a, b) => a == null || b < a ? b : a);
      return ListView(
        padding: const EdgeInsets.all(22),
        children: [
          Text(
            'records'.tr,
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 17),
          Row(
            children: [
              _stat('${items.length}', 'games'.tr),
              const SizedBox(width: 10),
              _stat('$wins', 'wins'.tr),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _stat(best == null ? '—' : _time(best), 'best'.tr),
              const SizedBox(width: 10),
              _stat(
                items.isEmpty
                    ? '0'
                    : _time(
                        items
                                .map((e) => e['seconds'] as int)
                                .reduce((a, b) => a + b) ~/
                            items.length,
                      ),
                'average'.tr,
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            'daily'.tr,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          _calendar(items),
          const SizedBox(height: 18),
          Text(
            'records'.tr,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          ...items
              .take(30)
              .map(
                (e) => ListTile(
                  leading: Icon(
                    e['won'] == true ? Icons.check_circle_outline : Icons.close,
                    color: e['won'] == true ? Colors.green : Colors.red,
                  ),
                  title: Text(
                    '${_difficultyLabel(Difficulty.values.byName(e['difficulty']))} · ${_time(e['seconds'] as int)}',
                  ),
                  subtitle: Text('${DateTime.parse(e['date']).toLocal()}'),
                  trailing: Text('${'mistakes'.tr} ${e['mistakes']}'),
                ),
              ),
        ],
      );
    },
  );
  Widget _stat(String value, String label) => Expanded(
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
            ),
            Text(label),
          ],
        ),
      ),
    ),
  );
  Widget _calendar(List<Map<String, dynamic>> items) {
    final now = DateTime.now();
    final days = DateTime(now.year, now.month + 1, 0).day;
    final completed = items.where((e) => e['won'] == true).map((e) {
      final d = DateTime.parse(e['date']).toLocal();
      return '${d.year}-${d.month}-${d.day}';
    }).toSet();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Text('${now.year}-${now.month.toString().padLeft(2, '0')}'),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 7,
              children: List.generate(days, (i) {
                final day = i + 1;
                final done = completed.contains(
                  '${now.year}-${now.month}-$day',
                );
                return Center(
                  child: CircleAvatar(
                    radius: 15,
                    backgroundColor: done
                        ? Theme.of(context).colorScheme.primaryContainer
                        : Colors.transparent,
                    child: Text(
                      '$day',
                      style: TextStyle(
                        fontSize: 11,
                        color: done
                            ? Theme.of(context).colorScheme.primary
                            : null,
                        fontWeight: done ? FontWeight.bold : null,
                      ),
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _settings() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Text(
        'settings'.tr,
        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 12),
      Text('theme'.tr, style: const TextStyle(fontWeight: FontWeight.w800)),
      Wrap(
        spacing: 8,
        children: [
          for (final mode in ThemeMode.values)
            ChoiceChip(
              label: Text(
                ({
                  ThemeMode.system: 'system',
                  ThemeMode.light: 'light',
                  ThemeMode.dark: 'dark',
                }[mode]!).tr,
              ),
              selected: mode == selectedTheme,
              onSelected: (_) {
                setState(() => selectedTheme = mode);
                widget.onTheme(mode);
                _save();
              },
            ),
        ],
      ),
      const SizedBox(height: 18),
      DropdownButtonFormField<String>(
        initialValue: language,
        decoration: InputDecoration(labelText: 'language'.tr),
        items: [
          DropdownMenuItem(value: 'system', child: Text('systemLanguage'.tr)),
          ...const [
            ('en', 'English'),
            ('ko', '한국어'),
            ('ja', '日本語'),
            ('zh_CN', '简体中文'),
            ('zh_TW', '繁體中文'),
            ('es', 'Español'),
            ('fr', 'Français'),
            ('de', 'Deutsch'),
            ('pt_BR', 'Português (Brasil)'),
          ].map((e) => DropdownMenuItem(value: e.$1, child: Text(e.$2))),
        ],
        onChanged: (v) {
          if (v == null) return;
          language = v;
          Get.updateLocale(
            v == 'system'
                ? (Get.deviceLocale ?? const Locale('en'))
                : Locale(v),
          );
          _save();
          setState(() {});
        },
      ),
      SwitchListTile(
        title: Text('colorMode'.tr),
        value: colorFriendly,
        onChanged: (value) {
          setState(() => colorFriendly = value);
          _save();
        },
      ),
      SwitchListTile(
        title: Text('autoNotesDesc'.tr),
        value: autoNotes,
        onChanged: (v) {
          setState(() => autoNotes = v);
          _save();
        },
      ),
      SwitchListTile(
        title: Text('duplicates'.tr),
        value: highlight,
        onChanged: (v) {
          setState(() => highlight = v);
          _save();
        },
      ),
      SwitchListTile(
        title: Text('timer'.tr),
        value: showTimer,
        onChanged: (v) {
          setState(() => showTimer = v);
          _save();
        },
      ),
      SwitchListTile(
        title: Text('mistakeLimit'.tr),
        subtitle: Text('practiceDesc'.tr),
        value: practice,
        onChanged: (v) {
          setState(() => practice = v);
          _save();
        },
      ),
      ListTile(
        title: Text('background'.tr),
        trailing: const Icon(Icons.palette_outlined),
        onTap: () => _pickColor(),
      ),
      ListTile(
        title: Text('newPuzzle'.tr),
        trailing: const Icon(Icons.add),
        onTap: () => _newGame(Difficulty.medium),
      ),
      ListTile(title: Text('saved'.tr), leading: const Icon(Icons.offline_pin)),
      const Divider(height: 30),
      ListTile(
        leading: const Icon(Icons.favorite_outline),
        title: Text('support'.tr),
        subtitle: Text('supportDesc'.tr),
        trailing: const Icon(Icons.chevron_right),
        onTap: _openSupport,
      ),
    ],
  );
  Future<void> _pickColor() async {
    final colors = [
      const Color(0xfff5f7f3),
      const Color(0xffeaf2eb),
      const Color(0xfffff1dc),
      const Color(0xffe8eff8),
      const Color(0xfff5e9ee),
    ];
    final color = await showModalBottomSheet<Color>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            for (final c in colors)
              InkWell(
                onTap: () => Navigator.pop(context, c),
                child: Container(
                  width: 60,
                  height: 60,
                  margin: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: c,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: Colors.black26),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (color != null) {
      setState(() => boardTint = color);
      _save();
    }
  }

  Future<void> _openSupport() async {
    await supportService.initialize(
      onComplete: (success) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(success ? 'supportThanks'.tr : 'purchaseFailed'.tr),
          ),
        );
      },
    );
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Obx(() {
            final products = supportService.products;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'support'.tr,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text('supportDesc'.tr),
                const SizedBox(height: 12),
                if (!supportService.available.value || products.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text('supportUnavailable'.tr),
                  )
                else
                  ...products.map(
                    (product) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(product.title),
                      subtitle: Text(product.description),
                      trailing: Text(
                        product.price,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      onTap: supportService.busy.value
                          ? null
                          : () => supportService.support(product),
                    ),
                  ),
                if (supportService.busy.value) const LinearProgressIndicator(),
              ],
            );
          }),
        ),
      ),
    );
  }

  String _time(int seconds) =>
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
}

class _AdBannerPlaceholder extends StatelessWidget {
  const _AdBannerPlaceholder();
  @override
  Widget build(BuildContext context) => Container(
    height: 52,
    margin: const EdgeInsets.fromLTRB(12, 0, 12, 7),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Center(
      child: Text(
        'AD',
        style: TextStyle(
          fontSize: 10,
          letterSpacing: 2,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ),
  );
}
