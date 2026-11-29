#!/usr/bin/env python3
"""선택한 셀의 정답 힌트 수정 패치.

프로젝트 루트에서 실행:
    python3 ~/Downloads/sudoku_selected_cell_hint_patch.py
사전 적용 검사: --dry-run
포맷, 분석, 관련 테스트 실행: --verify
다른 프로젝트 경로 지정: --project /path/to/sudoku

현재 GitHub main 소스 기준. 기존 변경 사항을 덮어쓰지 않으며
git apply --check 통과 후에만 적용합니다. 커밋과 push는 하지 않습니다.
"""
import argparse
import hashlib
import shutil
import subprocess
import sys
from pathlib import Path

PATCH = r'''diff --git a/lib/app/core/app_translations.dart b/lib/app/core/app_translations.dart
index 003ad96f51131de22b81c6303389c429bb9a84a6..ea0a18326194bf2377820e1b6aa44a655858dca4 100644
--- a/lib/app/core/app_translations.dart
+++ b/lib/app/core/app_translations.dart
@@ -5,6 +5,11 @@ class AppTranslations extends Translations {
       language == 'system' || _all.containsKey(language);
   static const Map<String, Map<String, String>> _all = {
     'en': {
+      'selectedCellHint': "Selected cell hint",
+      'logicalHint': "Whole-board logic hint",
+      'logicalHintOtherCell': "A whole-board logic hint may point to a different cell.",
+      'selectEmptyCell': "Select an empty cell to use a hint.",
+      'selectedCellReveal': "Here is the correct digit for the selected cell.",
       'hintXWing': 'X-Wing: two rows or columns restrict a digit to the same two crossing lines. Remove the digit from other cells on those lines.',
       'hintXYWing': 'XY-Wing: the pivot and two wings force one candidate in a wing. Remove it from cells that see both wings.',
       'shareFailed': "Could not share the result. Try again.",
@@ -124,6 +129,11 @@ class AppTranslations extends Translations {
       'apply': 'Apply',
     },
     'ko': {
+      'selectedCellHint': "선택한 셀 힌트",
+      'logicalHint': "전체 논리 힌트",
+      'logicalHintOtherCell': "전체 논리 힌트는 다른 셀을 안내할 수 있어요.",
+      'selectEmptyCell': "힌트를 사용할 빈칸을 선택하세요.",
+      'selectedCellReveal': "선택한 셀의 정답을 알려드려요.",
       'hintXWing': 'X-Wing: 두 행 또는 열에서 같은 숫자 후보가 동일한 두 위치에만 존재합니다. 교차하는 나머지 칸에서 그 후보를 제거하세요.',
       'hintXYWing': 'XY-Wing: 중심 칸과 두 날개 칸으로 인해 한 날개에는 공통 후보가 확정됩니다. 두 날개를 모두 보는 칸에서 해당 후보를 제거하세요.',
       'shareFailed': "결과를 공유할 수 없어요. 다시 시도해 주세요.",
@@ -235,6 +245,11 @@ class AppTranslations extends Translations {
       'apply': '적용',
     },
     'ja': {
+      'selectedCellHint': "選択マスのヒント",
+      'logicalHint': "盤面全体の論理ヒント",
+      'logicalHintOtherCell': "盤面全体のヒントは別のマスを示す場合があります。",
+      'selectEmptyCell': "空いているマスを選択してください。",
+      'selectedCellReveal': "選択したマスの正解を表示します。",
       'hintXWing': 'X-Wing：二つの行または列で同じ数字の候補が同じ二つの交差位置に限られます。他の交差位置から候補を除きます。',
       'hintXYWing': 'XY-Wing：軸と二つの翼により片方の翼に共通候補が確定します。両方の翼を見られるマスから候補を除きます。',
       'shareFailed': "結果を共有できませんでした。再試行してください。",
@@ -346,6 +361,11 @@ class AppTranslations extends Translations {
       'apply': '適用',
     },
     'es': {
+      'selectedCellHint': "Pista de la casilla seleccionada",
+      'logicalHint': "Pista lógica del tablero",
+      'logicalHintOtherCell': "La pista lógica del tablero puede señalar otra casilla.",
+      'selectEmptyCell': "Selecciona una casilla vacía para usar una pista.",
+      'selectedCellReveal': "Este es el número correcto de la casilla seleccionada.",
       'hintXWing': 'X-Wing: dos filas o columnas limitan un candidato a las mismas dos líneas cruzadas. Elimina ese candidato en las demás casillas de esas líneas.',
       'hintXYWing': 'XY-Wing: el pivote y las dos alas obligan a que el candidato común esté en una de las alas. Elimínalo de las casillas que ven ambas.',
       'shareFailed': "No se pudo compartir el resultado. Inténtalo de nuevo.",
@@ -465,6 +485,11 @@ class AppTranslations extends Translations {
       'apply': 'Aplicar',
     },
     'fr': {
+      'selectedCellHint': "Indice de la case sélectionnée",
+      'logicalHint': "Indice logique de la grille",
+      'logicalHintOtherCell': "Un indice logique de la grille peut désigner une autre case.",
+      'selectEmptyCell': "Sélectionnez une case vide pour utiliser un indice.",
+      'selectedCellReveal': "Voici le chiffre correct de la case sélectionnée.",
       'hintXWing': 'X-Wing : deux lignes ou colonnes limitent un candidat aux mêmes deux lignes croisées. Retirez ce candidat des autres cases de ces lignes.',
       'hintXYWing': 'XY-Wing : le pivot et les deux ailes imposent le candidat commun dans une aile. Retirez-le des cases qui voient les deux ailes.',
       'shareFailed': "Impossible de partager le résultat. Réessayez.",
@@ -586,6 +611,11 @@ class AppTranslations extends Translations {
       'apply': 'Appliquer',
     },
     'de': {
+      'selectedCellHint': "Hinweis für die gewählte Zelle",
+      'logicalHint': "Logikhinweis für das Spielfeld",
+      'logicalHintOtherCell': "Ein Logikhinweis kann auf eine andere Zelle verweisen.",
+      'selectEmptyCell': "Wähle eine leere Zelle für einen Hinweis.",
+      'selectedCellReveal': "Hier ist die richtige Zahl für die gewählte Zelle.",
       'hintXWing': 'X-Wing: Zwei Zeilen oder Spalten begrenzen einen Kandidaten auf dieselben zwei Querlinien. Entferne ihn aus deren übrigen Feldern.',
       'hintXYWing': 'XY-Wing: Drehpunkt und beide Flügel erzwingen den gemeinsamen Kandidaten in einem Flügel. Entferne ihn aus Feldern, die beide Flügel sehen.',
       'shareFailed':
@@ -706,6 +736,11 @@ class AppTranslations extends Translations {
       'apply': 'Anwenden',
     },
     'pt_BR': {
+      'selectedCellHint': "Dica da célula selecionada",
+      'logicalHint': "Dica lógica do tabuleiro",
+      'logicalHintOtherCell': "Uma dica lógica do tabuleiro pode indicar outra célula.",
+      'selectEmptyCell': "Selecione uma célula vazia para usar uma dica.",
+      'selectedCellReveal': "Este é o número correto da célula selecionada.",
       'hintXWing': 'X-Wing: duas linhas ou colunas restringem um candidato às mesmas duas linhas cruzadas. Remova-o das outras células nessas linhas.',
       'hintXYWing': 'XY-Wing: o pivô e as duas asas obrigam que o candidato comum esteja em uma asa. Remova-o das células que veem ambas.',
       'shareFailed':
@@ -826,6 +861,11 @@ class AppTranslations extends Translations {
       'apply': 'Aplicar',
     },
     'zh_CN': {
+      'selectedCellHint': "所选单元格提示",
+      'logicalHint': "全盘逻辑提示",
+      'logicalHintOtherCell': "全盘逻辑提示可能指向其他单元格。",
+      'selectEmptyCell': "请选择一个空白单元格以使用提示。",
+      'selectedCellReveal': "这是所选单元格的正确数字。",
       'hintXWing': 'X-Wing：两行或两列的同一候选数字只出现在相同的两个交叉位置。删除这些交叉线中其他格子的该候选数字。',
       'hintXYWing': 'XY-Wing：中心格和两个翼格使共同候选数字必定出现在其中一翼。删除同时与两个翼格相关的格子的该候选数字。',
       'shareFailed': "无法分享结果，请重试。",
@@ -937,6 +977,11 @@ class AppTranslations extends Translations {
       'apply': '应用',
     },
     'zh_TW': {
+      'selectedCellHint': "所選儲存格提示",
+      'logicalHint': "全盤邏輯提示",
+      'logicalHintOtherCell': "全盤邏輯提示可能指向其他儲存格。",
+      'selectEmptyCell': "請選擇空白儲存格以使用提示。",
+      'selectedCellReveal': "這是所選儲存格的正確數字。",
       'hintXWing': 'X-Wing：兩行或兩列的同一候選數字只出現在相同的兩個交叉位置。刪除這些交叉線中其他格子的該候選數字。',
       'hintXYWing': 'XY-Wing：中心格和兩個翼格使共同候選數字必定出現在其中一翼。刪除同時與兩個翼格相關的格子的該候選數字。',
       'shareFailed': "無法分享結果，請重試。",
diff --git a/lib/app/sudoku/engine/sudoku_engine.dart b/lib/app/sudoku/engine/sudoku_engine.dart
index bd9abecd4a32606c9479fc4af106c41db90c77b8..d94a390412f041e5647addad2a1d8df68638a644 100644
--- a/lib/app/sudoku/engine/sudoku_engine.dart
+++ b/lib/app/sudoku/engine/sudoku_engine.dart
@@ -130,6 +130,50 @@ class SudokuEngine {
     return _findStep(board, candidateGrid(board, excluded), advanced: true);
   }
 
+  /// Finds a placement on exactly the requested empty cell. A null result
+  /// means no immediate naked/hidden single was found for that cell.
+  /// Never substitutes a logical move somewhere else on the board.
+  static SudokuHint? findHintForCell(
+    List<int> board,
+    int target, {
+    List<List<int>>? excluded,
+  }) {
+    if (!isValidPartial(board) ||
+        target < 0 ||
+        target >= 81 ||
+        board[target] != 0) {
+      return null;
+    }
+    final options = candidateGrid(board, excluded);
+    for (var i = 0; i < 81; i++) {
+      if (board[i] == 0 && options[i].isEmpty) return null;
+    }
+    final candidates = options[target];
+    if (candidates.length == 1) {
+      return SudokuHint(
+        technique: HintTechnique.nakedSingle,
+        cells: [target],
+        value: candidates.single,
+        explanationKey: 'hintNakedSingle',
+      );
+    }
+    for (var u = 0; u < 27; u++) {
+      final unit = _unitCells(u);
+      if (!unit.contains(target)) continue;
+      for (final digit in candidates) {
+        if (unit.every((i) => i == target || !options[i].contains(digit))) {
+          return SudokuHint(
+            technique: HintTechnique.hiddenSingle,
+            cells: [target],
+            value: digit,
+            explanationKey: 'hintHiddenSingle',
+          );
+        }
+      }
+    }
+    return null;
+  }
+
   static SudokuHint? _findStep(
     List<int> board,
     List<Set<int>> options, {
diff --git a/lib/app/ui/app_shell.dart b/lib/app/ui/app_shell.dart
index fabce699fe3f5f21d4f03283ee61ffbf8726d48c..7b9aef74fb0eaddb1d7b0f551d8db51436dbde95 100644
--- a/lib/app/ui/app_shell.dart
+++ b/lib/app/ui/app_shell.dart
@@ -39,6 +39,8 @@ Map<String, Object?> _generatePuzzleInBackground(Map<String, int> args) {
   };
 }
 
+enum _HintScope { selectedCell, wholeBoard }
+
 Locale appLocale(String code) {
   final parts = code.split('_');
   return Locale(parts.first, parts.length > 1 ? parts[1] : null);
@@ -1411,6 +1413,8 @@ class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
   Future<void> _hint() async {
     if (!_canPlay) return;
     final active = game!;
+    // Freeze the user's selected cell before any dialog/ad awaits.
+    final target = selected;
     setState(() => _hintBusy = true);
     try {
       if (List.generate(81, (i) => i).any(
@@ -1419,12 +1423,27 @@ class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
         Get.snackbar('hint'.tr, 'fixMistakes'.tr);
         return;
       }
-      final hint = SudokuEngine.findHint(
+      if (target < 0 ||
+          target >= 81 ||
+          active.puzzle[target] != 0 ||
+          active.board[target] != 0) {
+        Get.snackbar('hint'.tr, 'selectEmptyCell'.tr);
+        return;
+      }
+      final candidate = SudokuEngine.findHintForCell(
+        active.board,
+        target,
+        excluded: active.excluded,
+      );
+      // If direct logic cannot explain the selected digit, reveal only
+      // that digit from the already verified unique solution.
+      final cellHint = candidate?.value == active.solution[target]
+          ? candidate
+          : null;
+      final logicalHint = SudokuEngine.findHint(
         active.board,
         excluded: active.excluded,
       );
-      final revealIndex = active.board.indexWhere((n) => n == 0);
-      if (hint == null && revealIndex == -1) return;
       if (!active.canRevealHint) {
         final watch = await Get.dialog<bool>(
           AlertDialog(
@@ -1454,24 +1473,49 @@ class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
       }
       if (!mounted || !identical(game, active)) return;
       // Ask before exposing any answer; cancelled confirmation costs nothing.
-      final reveal = await Get.dialog<bool>(
+      final scope = await Get.dialog<_HintScope>(
         AlertDialog(
-          title: Text('hint'.tr),
-          content: Text('hintConfirm'.tr),
+          title: Text('selectedCellHint'.tr),
+          scrollable: true,
+          content: Column(
+            mainAxisSize: MainAxisSize.min,
+            crossAxisAlignment: CrossAxisAlignment.start,
+            children: [
+              Text(
+                'R${target ~/ 9 + 1}C${target % 9 + 1}',
+                style: Theme.of(context).textTheme.titleMedium,
+              ),
+              const SizedBox(height: 8),
+              Text('hintConfirm'.tr),
+              if (logicalHint != null) ...[
+                const SizedBox(height: 12),
+                Text('logicalHintOtherCell'.tr),
+              ],
+            ],
+          ),
           actions: [
             TextButton(
-              onPressed: () => Get.back(result: false),
+              onPressed: () => Get.back<_HintScope>(),
               child: Text('cancel'.tr),
             ),
+            if (logicalHint != null)
+              TextButton(
+                onPressed: () => Get.back(result: _HintScope.wholeBoard),
+                child: Text('logicalHint'.tr),
+              ),
             FilledButton(
-              onPressed: () => Get.back(result: true),
-              child: Text('hint'.tr),
+              key: const ValueKey('revealSelectedCellHint'),
+              onPressed: () => Get.back(result: _HintScope.selectedCell),
+              child: Text('selectedCellHint'.tr),
             ),
           ],
         ),
       );
-      if (reveal != true || !mounted || !identical(game, active)) return;
-      if (!active.consumeHint()) return;
+      if (scope == null || !mounted || !identical(game, active)) return;
+      final useLogicalHint = scope == _HintScope.wholeBoard;
+      if (useLogicalHint && logicalHint == null) return;
+      final hint = useLogicalHint ? logicalHint : cellHint;
+      if (active.board[target] != 0 || !active.consumeHint()) return;
       // Persist before the clue is revealed, so cancel/relaunch cannot refund it.
       active.selected = selected;
       active.noteMode = noteMode;
@@ -1484,8 +1528,8 @@ class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
       }
       if (!mounted || !identical(game, active)) return;
       setState(() {});
-      final cells = hint?.cells ?? [revealIndex];
-      final value = hint?.value ?? active.solution[revealIndex];
+      final cells = hint?.cells ?? [target];
+      final value = hint?.value ?? active.solution[target];
       final eliminations = hint?.eliminations ?? const <int, Set<int>>{};
       final placement = eliminations.isEmpty;
       final description = placement
@@ -1498,10 +1542,12 @@ class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
                 .join('\n');
       final accepted = await Get.dialog<bool>(
         AlertDialog(
-          title: Text('hint'.tr),
+          title: Text(
+            (useLogicalHint ? 'logicalHint' : 'selectedCellHint').tr,
+          ),
           content: SingleChildScrollView(
             child: Text(
-              '${(hint?.explanationKey ?? 'hintReveal').tr}\n${'hintCells'.tr}: ${cells.map((i) => 'R${i ~/ 9 + 1}C${i % 9 + 1}').join(', ')}\n$description',
+              '${(hint?.explanationKey ?? 'selectedCellReveal').tr}\n${'hintCells'.tr}: ${cells.map((i) => 'R${i ~/ 9 + 1}C${i % 9 + 1}').join(', ')}\n$description',
             ),
           ),
           actions: [
@@ -1526,7 +1572,9 @@ class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
         'at': DateTime.now().toUtc().toIso8601String(),
       });
       if (placement) {
-        selected = cells.first;
+        // Default scope is strictly tied to the frozen target; only the
+        // explicitly requested whole-board hint may change selection.
+        selected = useLogicalHint ? cells.first : target;
         active.board[selected] = value;
         hintedCells
           ..clear()
diff --git a/test/unit/selected_cell_hint_test.dart b/test/unit/selected_cell_hint_test.dart
new file mode 100644
index 0000000000000000000000000000000000000000..74b749afddb0e702082a0a89710a868670c75a16
--- /dev/null
+++ b/test/unit/selected_cell_hint_test.dart
@@ -0,0 +1,31 @@
+import 'package:daily_sudoku/app/sudoku/engine/sudoku_engine.dart';
+import 'package:flutter_test/flutter_test.dart';
+
+void main() {
+  final solution = List.generate(
+    81,
+    (i) => ((i ~/ 9) * 3 + i ~/ 27 + i % 9) % 9 + 1,
+  );
+
+  test('hint targets selected cell instead of first global move', () {
+    final board = [...solution]
+      ..[0] = 0
+      ..[80] = 0;
+    expect(SudokuEngine.findHint(board)!.cells, [0]);
+    final hint = SudokuEngine.findHintForCell(board, 80);
+    expect(hint, isNotNull);
+    expect(hint!.cells, [80]);
+    expect(hint.isPlacement, isTrue);
+    expect(hint.value, solution[80]);
+    expect(hint.technique, HintTechnique.nakedSingle);
+    expect(board[80], 0);
+  });
+
+  test('filled cell, invalid index and unavailable logic return null', () {
+    expect(SudokuEngine.findHintForCell(solution, 0), isNull);
+    expect(SudokuEngine.findHintForCell(solution, -1), isNull);
+    expect(SudokuEngine.findHintForCell(solution, 81), isNull);
+    expect(SudokuEngine.findHintForCell([], 0), isNull);
+    expect(SudokuEngine.findHintForCell(List.filled(81, 0), 40), isNull);
+  });
+}
diff --git a/test/widget/app_shell_test.dart b/test/widget/app_shell_test.dart
index eed3a5147970423b878228600cc72520e0e3c678..9465199642a0ac4b14eb1be96fa83673e3147f05 100644
--- a/test/widget/app_shell_test.dart
+++ b/test/widget/app_shell_test.dart
@@ -2,6 +2,7 @@ import 'package:daily_sudoku/app/data/models/game_state.dart';
 import 'package:daily_sudoku/app/services/ads/ad_service.dart';
 import 'package:daily_sudoku/app/services/purchases/support_service.dart';
 import 'package:daily_sudoku/app/services/storage/local_store.dart';
+import 'package:daily_sudoku/app/sudoku/engine/sudoku_engine.dart';
 import 'package:daily_sudoku/main.dart';
 import 'package:flutter/material.dart';
 import 'package:flutter/services.dart';
@@ -219,7 +220,7 @@ void main() {
       await tester.ensureVisible(hint);
       await tester.tap(hint);
       await tester.pumpAndSettle();
-      await tester.tap(find.widgetWithText(FilledButton, 'Hint'));
+      await tester.tap(find.byKey(const ValueKey('revealSelectedCellHint')));
       await tester.pumpAndSettle();
       expect(store.saved.hints, 1);
       await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
@@ -229,4 +230,67 @@ void main() {
       await close(tester);
     },
   );
+
+  testWidgets('selected cell hint never fills a different cell', (
+    tester,
+  ) async {
+    final store = await launch(tester, const Size(420, 900));
+    final before = [...store.saved.board];
+    final logical = SudokuEngine.findHint(before);
+    expect(logical, isNotNull);
+    final alternatives = List.generate(81, (i) => i)
+        .where((i) => before[i] == 0 && !logical!.cells.contains(i))
+        .toList();
+    expect(alternatives, isNotEmpty);
+    final target = alternatives.firstWhere(
+      (i) => SudokuEngine.findHintForCell(before, i) == null,
+      orElse: () => alternatives.first,
+    );
+    final cell = find.byKey(ValueKey('sudokuCell-$target'));
+    await tester.ensureVisible(cell);
+    await tester.tap(cell);
+    await tester.pumpAndSettle();
+    final hint = find.text('Hint').last;
+    await tester.ensureVisible(hint);
+    await tester.tap(hint);
+    await tester.pumpAndSettle();
+    expect(find.text('Whole-board logic hint'), findsOneWidget);
+    await tester.tap(find.byKey(const ValueKey('revealSelectedCellHint')));
+    await tester.pumpAndSettle();
+    expect(store.saved.board, before);
+    expect(store.saved.hints, 1);
+    expect(
+      find.textContaining('R${target ~/ 9 + 1}C${target % 9 + 1}'),
+      findsOneWidget,
+    );
+    await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
+    await tester.pumpAndSettle();
+    final expected = [...before]..[target] = store.saved.solution[target];
+    expect(store.saved.board, expected);
+    expect(store.saved.selected, target);
+    expect(store.saved.hints, 1);
+    expect(tester.takeException(), isNull);
+    await close(tester);
+  });
+
+  testWidgets('hint on a given cell does not consume a hint', (tester) async {
+    final store = await launch(tester, const Size(420, 900));
+    final before = [...store.saved.board];
+    final target = before.indexWhere((value) => value != 0);
+    final cell = find.byKey(ValueKey('sudokuCell-$target'));
+    await tester.ensureVisible(cell);
+    await tester.tap(cell);
+    await tester.pumpAndSettle();
+    final hint = find.text('Hint').last;
+    await tester.ensureVisible(hint);
+    await tester.tap(hint);
+    await tester.pumpAndSettle();
+    expect(find.text('Select an empty cell to use a hint.'), findsOneWidget);
+    expect(store.saved.hints, 0);
+    expect(store.saved.board, before);
+    expect(find.byKey(const ValueKey('revealSelectedCellHint')), findsNothing);
+    await tester.pump(const Duration(seconds: 4));
+    await tester.pumpAndSettle();
+    await close(tester);
+  });
 }
'''
PATCH_SHA256 = '86188e4d487f4442d526cc0409175e7c14def3071f57b9b9d80520f0da8679bb'


FILES = [
    "lib/app/core/app_translations.dart",
    "lib/app/sudoku/engine/sudoku_engine.dart",
    "lib/app/ui/app_shell.dart",
    "test/unit/selected_cell_hint_test.dart",
    "test/widget/app_shell_test.dart",
]


def main():
    parser = argparse.ArgumentParser(description="선택 셀 힌트 수정")
    parser.add_argument("--project", type=Path, default=Path.cwd())
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--verify", action="store_true")
    args = parser.parse_args()
    root = args.project.expanduser().resolve()
    if not all((root / name).is_file() for name in FILES if name != FILES[3]):
        parser.error("스도쿠 프로젝트 루트에서 실행하거나 --project를 지정하세요.")
    if not shutil.which("git"):
        parser.error("Git 설치가 필요합니다.")
    data = PATCH.encode("utf-8")
    if hashlib.sha256(data).hexdigest() != PATCH_SHA256:
        parser.error("패치 데이터가 변형되었습니다.")

    def apply(*flags):
        return subprocess.run(
            ["git", "apply", *flags, "-"], cwd=root, input=data,
            capture_output=True,
        )

    reverse = apply("--reverse", "--check")
    if reverse.returncode == 0:
        print("이미 적용된 패치입니다.")
    else:
        check = apply("--check")
        if check.returncode != 0:
            print("패치를 적용할 수 없습니다. 기존 파일은 변경하지 않았습니다.", file=sys.stderr)
            print(check.stderr.decode(errors="replace"), file=sys.stderr)
            return 1
        if args.dry_run:
            print("적용 사전 검사 성공. 변경한 파일은 없습니다.")
            return 0
        result = apply()
        if result.returncode != 0:
            print(result.stderr.decode(errors="replace"), file=sys.stderr)
            return 1
        print("선택한 셀 힌트 수정 완료 (5개 파일).")
    if args.verify and not args.dry_run:
        if not (shutil.which("dart") and shutil.which("flutter")):
            print("패치는 적용되었지만 Dart/Flutter SDK를 찾지 못했습니다.", file=sys.stderr)
            return 1
        for cmd in [
            ["dart", "format", *FILES],
            ["flutter", "analyze"],
            ["flutter", "test", "test/unit/selected_cell_hint_test.dart",
             "test/widget/app_shell_test.dart"],
        ]:
            print("+", " ".join(cmd), flush=True)
            result = subprocess.run(cmd, cwd=root)
            if result.returncode:
                return result.returncode
    print("프로젝트에서 flutter run으로 확인해 주세요.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
