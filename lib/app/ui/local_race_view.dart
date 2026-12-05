import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../features/race_peer_board.dart';
import '../features/puzzle_features.dart';
import '../core/enums/difficulty.dart';
import '../sudoku/engine/sudoku_engine.dart';

/// A private IPv4 room, opened only by explicit user action.
bool privateIpv4(String text) {
  final parts = text.split('.');
  if (parts.length != 4) return false;
  final values = parts.map(int.tryParse).toList();
  if (values.any((v) => v == null || v < 0 || v > 255)) return false;
  return values[0] == 10 ||
      (values[0] == 192 && values[1] == 168) ||
      (values[0] == 172 && values[1]! >= 16 && values[1]! <= 31);
}

List<int> _racePuzzle(int seed) => SudokuEngine.generate(seed: seed, clues: 40);
(List<int>, List<int>) _decodeRace(String code) {
  final puzzle = PuzzleCode.decode(code).$1;
  return (puzzle, SudokuEngine.solveCopy(puzzle));
}

/// Authenticated AES-256-GCM frames using the OS crypto provider.
class _Wire {
  _Wire(this.socket, this.key, this.host, this.receive, this.closed) {
    subscription = socket.listen(
      _bytes,
      onError: (Object _) => close(),
      onDone: close,
    );
  }
  final Socket socket;
  final Uint8List key;
  final bool host;
  final void Function(Map<String, dynamic>) receive;
  final VoidCallback closed;
  late final StreamSubscription<Uint8List> subscription;
  final _buffer = <int>[];
  static const channel = MethodChannel('daily_sudoku/surface');
  Future<void> incoming = Future.value(), outgoing = Future.value();
  int tx = 0, rx = 0, inQueued = 0, outQueued = 0;
  bool ended = false;
  Uint8List nonce(int count, bool fromHost) {
    final bytes = ByteData(12);
    bytes.setUint32(0, fromHost ? 0x48535431 : 0x434c5431, Endian.big);
    bytes.setUint64(4, count, Endian.big);
    return bytes.buffer.asUint8List();
  }

  Future<Uint8List> crypt(Uint8List input, Uint8List nonce, bool seal) async {
    final data = await channel.invokeMethod<Uint8List>('raceCrypt', {
      'key': key,
      'nonce': nonce,
      'data': input,
      'seal': seal,
    });
    if (data == null) throw const FormatException('Crypto unavailable');
    return data;
  }

  void _bytes(Uint8List data) {
    if (ended) return;
    try {
      for (final byte in data) {
        if (byte == 10) {
          final line = ascii.decode(_buffer);
          _buffer.clear();
          if (++inQueued > 32) throw const FormatException('Queue limit');
          incoming = incoming.then((_) async {
            try {
              if (ended) return;
              final cipher = base64Url.decode(line);
              if (cipher.length < 16 || cipher.length > 2064) {
                throw const FormatException();
              }
              final decoded = await crypt(cipher, nonce(rx++, !host), false);
              if (ended) return;
              final msg = jsonDecode(utf8.decode(decoded));
              if (msg is! Map<String, dynamic>) throw const FormatException();
              receive(msg);
            } catch (_) {
              close();
            } finally {
              inQueued--;
            }
          });
        } else {
          _buffer.add(byte);
          if (_buffer.length > 2800) throw const FormatException('Frame limit');
        }
      }
    } catch (_) {
      close();
    }
  }

  void send(Map<String, Object?> message) {
    if (ended) return;
    if (++outQueued > 32) {
      close();
      return;
    }
    outgoing = outgoing.then((_) async {
      try {
        if (ended) return;
        final bytes = Uint8List.fromList(utf8.encode(jsonEncode(message)));
        if (bytes.length > 2048) throw const FormatException();
        final sealed = await crypt(bytes, nonce(tx++, host), true);
        if (!ended) socket.write('${base64Url.encode(sealed)}\n');
      } catch (_) {
        close();
      } finally {
        outQueued--;
      }
    });
  }

  void close() {
    if (ended) return;
    ended = true;
    unawaited(subscription.cancel());
    socket.destroy();
    closed();
  }
}

class LocalRaceView extends StatefulWidget {
  const LocalRaceView({super.key});
  @override
  State<LocalRaceView> createState() => _LocalRaceViewState();
}

class _LocalRaceViewState extends State<LocalRaceView>
    with WidgetsBindingObserver {
  final entry = TextEditingController();
  ServerSocket? server;
  _Wire? wire;
  Timer? deadline, ticker;
  final clock = Stopwatch();
  final matchClock = Stopwatch();
  RacePeerBoard? peerBoard;
  bool recorded = false;
  List<Map<String, dynamic>> history = [];
  Future<void> _history() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = jsonDecode(prefs.getString('race.history.v1') ?? '[]');
      if (raw is List && mounted) {
        setState(
          () => history = raw
              .whereType<Map<String, dynamic>>()
              .take(100)
              .toList(),
        );
      }
    } catch (_) {}
  }

  Future<void> _record() async {
    if (recorded || ownFinish == null || peerFinish == null) return;
    recorded = true;
    final result = {
      'date': DateTime.now().toUtc().toIso8601String(),
      'own': ownFinish,
      'peer': peerFinish,
    };
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = jsonDecode(prefs.getString('race.history.v1') ?? '[]');
      final next = [
        result,
        if (raw is List) ...raw.whereType<Map<String, dynamic>>(),
      ].take(100).toList();
      if (!await prefs.setString('race.history.v1', jsonEncode(next))) {
        throw StateError('Save failed');
      }
      if (mounted) setState(() => history = next);
    } catch (_) {
      if (mounted) Get.snackbar('appTitle'.tr, 'storageError'.tr);
    }
  }

  List<int>? puzzle, solution;
  List<int> board = [];
  String? room, error;
  Uint8List? roomKey;
  bool host = false,
      busy = false,
      started = false,
      disposed = false,
      ended = false,
      preparing = false,
      discovering = false;
  int selected = 0, peerCorrect = 0;
  int generation = 0;
  int? ownFinish, peerFinish;
  int get total => puzzle?.where((n) => n == 0).length ?? 0;
  int get correct => puzzle == null
      ? 0
      : List.generate(
          81,
          (i) => i,
        ).where((i) => puzzle![i] == 0 && board[i] == solution![i]).length;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_history());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      if (busy || started || server != null) _end('surface_race_closed');
    }
  }

  void _stopAdvertise() {
    unawaited(
      const MethodChannel(
        'daily_sudoku/surface',
      ).invokeMethod<void>('raceStopAdvertise').catchError((Object _) {}),
    );
  }

  void _end(String? reason) {
    generation++;
    _stopAdvertise();
    ended = true;
    deadline?.cancel();
    ticker?.cancel();
    clock.stop();
    matchClock.stop();
    final s = server;
    server = null;
    if (s != null) unawaited(s.close());
    final w = wire;
    wire = null;
    w?.close();
    roomKey = null;
    room = null;
    if (!disposed && mounted) {
      setState(() {
        busy = false;
        error = reason;
      });
    }
  }

  @override
  void dispose() {
    disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _end(null);
    entry.dispose();
    super.dispose();
  }

  void _reset() {
    ended = false;
    started = false;
    host = false;
    preparing = false;
    room = null;
    roomKey = null;
    error = null;
    puzzle = null;
    solution = null;
    board = [];
    ownFinish = null;
    peerFinish = null;
    peerCorrect = 0;
    clock.reset();
    matchClock.reset();
    peerBoard = null;
    recorded = false;
  }

  void _timeout(Duration limit) {
    deadline?.cancel();
    deadline = Timer(limit, () => _end('surface_race_closed'));
  }

  Future<void> _host() async {
    if (busy || started) return;
    setState(() {
      _reset();
      busy = true;
      host = true;
    });
    final attempt = ++generation;
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      );
      final ips = interfaces
          .expand((i) => i.addresses)
          .where((ip) => privateIpv4(ip.address))
          .toList();
      if (ips.isEmpty) throw StateError('No private address');
      final generated = await compute(
        _racePuzzle,
        Random.secure().nextInt(1 << 31),
      );
      final code = PuzzleCode.encode(generated, Difficulty.easy);
      final decoded = await compute(_decodeRace, code);
      if (!mounted || ended || attempt != generation) return;
      puzzle = decoded.$1;
      solution = decoded.$2;
      final secure = Random.secure();
      roomKey = Uint8List.fromList(
        List.generate(32, (_) => secure.nextInt(256)),
      );
      final opened = await ServerSocket.bind(ips.first, 0);
      if (!mounted || ended || attempt != generation) {
        await opened.close();
        return;
      }
      server = opened;
      unawaited(
        const MethodChannel('daily_sudoku/surface')
            .invokeMethod<bool>('raceAdvertise', opened.port)
            .then<void>((_) {})
            .catchError((Object _) {}),
      );
      setState(
        () => room =
            '${ips.first.address}:${opened.port}:${base64Url.encode(roomKey!)}',
      );
      _timeout(const Duration(minutes: 3));
      opened.listen((socket) {
        if (ended ||
            wire != null ||
            !privateIpv4(socket.remoteAddress.address)) {
          socket.destroy();
          return;
        }
        _attach(socket);
        _timeout(const Duration(seconds: 20));
      }, onError: (Object _) => _end('surface_race_closed'));
    } catch (_) {
      if (mounted && !ended && attempt == generation) {
        _end('surface_race_error');
      }
    }
  }

  Future<void> _discover() async {
    if (busy || started || discovering) return;
    setState(() => discovering = true);
    try {
      final values =
          await const MethodChannel(
            'daily_sudoku/surface',
          ).invokeListMethod<dynamic>('raceDiscover') ??
          [];
      final rooms = <({String name, String ip, int port})>[];
      for (final value in values.take(12)) {
        if (value is! Map ||
            value['host'] is! String ||
            value['port'] is! int) {
          continue;
        }
        final host = value['host'] as String, port = value['port'] as int;
        if (port < 1 || port > 65535) continue;
        try {
          final addresses = await InternetAddress.lookup(
            host,
            type: InternetAddressType.IPv4,
          ).timeout(const Duration(seconds: 2));
          final private = addresses
              .where((a) => privateIpv4(a.address))
              .toList();
          if (private.isNotEmpty) {
            rooms.add((
              name: value['name']?.toString() ?? 'Sudoku',
              ip: private.first.address,
              port: port,
            ));
          }
        } catch (_) {}
      }
      if (!mounted || busy || started) return;
      if (rooms.isEmpty) {
        Get.snackbar('surface_local_race'.tr, 'surface_race_none'.tr);
        return;
      }
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('surface_race_discover'.tr),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('surface_race_discover_help'.tr),
              for (final room in rooms)
                ListTile(
                  title: Text(room.name),
                  subtitle: Text('${room.ip}:${room.port}'),
                  onTap: () => Navigator.pop(ctx, '${room.ip}:${room.port}:'),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('cancel'.tr),
            ),
          ],
        ),
      );
      if (choice != null && mounted) entry.text = choice;
    } catch (_) {
      if (mounted) {
        Get.snackbar('surface_local_race'.tr, 'surface_race_none'.tr);
      }
    } finally {
      if (mounted) setState(() => discovering = false);
    }
  }

  Future<void> _join() async {
    if (busy || started) return;
    final parts = entry.text.trim().split(':');
    final port = parts.length == 3 ? int.tryParse(parts[1]) : null;
    if (parts.length != 3 ||
        !privateIpv4(parts[0]) ||
        port == null ||
        port < 1 ||
        port > 65535 ||
        !RegExp(r'^[A-Za-z0-9_-]{43}=$').hasMatch(parts[2])) {
      setState(() => error = 'surface_race_error');
      return;
    }
    setState(() {
      _reset();
      busy = true;
      roomKey = base64Url.decode(parts[2]);
    });
    final attempt = ++generation;
    try {
      final socket = await Socket.connect(
        parts[0],
        port,
        timeout: const Duration(seconds: 10),
      );
      if (!mounted || ended || attempt != generation) {
        socket.destroy();
        return;
      }
      _attach(socket);
      _timeout(const Duration(seconds: 20));
      wire?.send({'type': 'join'});
    } catch (_) {
      if (mounted && !ended && attempt == generation) {
        _end('surface_race_error');
      }
    }
  }

  void _attach(Socket socket) {
    wire = _Wire(socket, roomKey!, host, _message, () {
      if (!ended) _end('surface_race_closed');
    });
  }

  Future<void> _prepare(String code) async {
    final attempt = generation;
    try {
      final decoded = await compute(_decodeRace, code);
      if (!mounted || ended || attempt != generation) return;
      puzzle = decoded.$1;
      solution = decoded.$2;
      wire?.send({'type': 'ready'});
    } catch (_) {
      if (mounted && !ended && attempt == generation) {
        _end('surface_race_error');
      }
    }
  }

  void _message(Map<String, dynamic> msg) {
    if (ended || !mounted) return;
    final type = msg['type'];
    if (!started) {
      if (host && type == 'join' && !preparing) {
        preparing = true;
        _stopAdvertise();
        final s = server;
        server = null;
        if (s != null) unawaited(s.close());
        wire?.send({
          'type': 'puzzle',
          'code': PuzzleCode.encode(puzzle!, Difficulty.easy),
        });
      } else if (!host &&
          type == 'puzzle' &&
          !preparing &&
          msg['code'] is String &&
          (msg['code'] as String).length <= 110) {
        preparing = true;
        unawaited(_prepare(msg['code'] as String));
      } else if (host && type == 'ready' && preparing && puzzle != null) {
        wire?.send({'type': 'start'});
        _start();
      } else if (!host && type == 'start' && preparing && puzzle != null) {
        _start();
      } else {
        _end('surface_race_error');
      }
      return;
    }
    if (type == 'move' && peerFinish == null) {
      if (peerBoard?.apply(msg['index'], msg['value']) != true) {
        _end('surface_race_error');
        return;
      }
      setState(() => peerCorrect = peerBoard!.correct);
    } else if (type == 'finish' && peerFinish == null) {
      if (peerBoard?.validFinish(
            msg['seconds'],
            matchClock.elapsed.inSeconds,
          ) !=
          true) {
        _end('surface_race_error');
        return;
      }
      setState(() => peerFinish = msg['seconds'] as int);
      unawaited(_record());
    } else {
      _end('surface_race_error');
    }
  }

  void _start() {
    deadline?.cancel();
    _timeout(const Duration(hours: 1));
    setState(() {
      started = true;
      busy = false;
      board = [...puzzle!];
      selected = board.indexOf(0);
    });
    peerBoard = RacePeerBoard(puzzle!, solution!);
    matchClock.start();
    clock.start();
    ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !ended) setState(() {});
    });
  }

  void _input(int n) {
    if (ended || ownFinish != null || selected < 0 || puzzle![selected] != 0) {
      return;
    }
    setState(() {
      board[selected] = n;
      if (correct == total) {
        ownFinish = clock.elapsed.inSeconds;
        clock.stop();
      }
    });
    wire?.send({'type': 'move', 'index': selected, 'value': n});
    if (ownFinish != null) {
      wire?.send({'type': 'finish', 'seconds': ownFinish});
      unawaited(_record());
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text('surface_local_race'.tr)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('surface_race_help'.tr),
            Text('surface_race_private'.tr),
            if (error != null)
              Text(error!.tr, style: TextStyle(color: colors.error)),
            if (!started) ...[
              if (history.isNotEmpty)
                ExpansionTile(
                  title: Text('surface_race_history'.tr),
                  children: [
                    for (final r in history)
                      ListTile(
                        title: Text(
                          '${'surface_race_you'.tr}: ${r['own']}s · ${'surface_race_peer'.tr}: ${r['peer']}s',
                        ),
                        subtitle: Text(r['date']?.toString() ?? ''),
                      ),
                  ],
                ),
              FilledButton(
                onPressed: busy ? null : _host,
                child: Text('surface_race_host'.tr),
              ),
              if (room != null) ...[
                SelectableText(room!),
                TextButton(
                  onPressed: () =>
                      Clipboard.setData(ClipboardData(text: room!)),
                  child: Text('copy'.tr),
                ),
              ],
              TextField(
                controller: entry,
                enabled: !busy,
                decoration: const InputDecoration(hintText: 'IP:port:…'),
              ),
              OutlinedButton(
                onPressed: busy || discovering ? null : _discover,
                child: Text('surface_race_discover'.tr),
              ),
              OutlinedButton(
                onPressed: busy || discovering ? null : _join,
                child: Text('surface_race_join'.tr),
              ),
              if (busy || discovering) const LinearProgressIndicator(),
            ] else ...[
              Text(
                '${'surface_race_you'.tr} · $correct/$total · ${ownFinish ?? clock.elapsed.inSeconds}s',
              ),
              LinearProgressIndicator(value: total == 0 ? 0 : correct / total),
              Text(
                '${'surface_race_peer'.tr} · $peerCorrect/$total${peerFinish == null ? '' : ' · ${peerFinish}s'}',
              ),
              LinearProgressIndicator(
                value: total == 0 ? 0 : peerCorrect / total,
              ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: GridView.builder(
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: 81,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 9,
                          ),
                      itemBuilder: (_, i) => InkWell(
                        onTap: ended || ownFinish != null
                            ? null
                            : () => setState(() => selected = i),
                        child: Container(
                          decoration: BoxDecoration(
                            color: board[i] != 0 && board[i] != solution![i]
                                ? colors.errorContainer
                                : selected == i
                                ? colors.primaryContainer
                                : colors.surface,
                            border: Border(
                              left: BorderSide(
                                color: colors.outline,
                                width: i % 3 == 0 ? 2 : .5,
                              ),
                              top: BorderSide(
                                color: colors.outline,
                                width: i ~/ 9 % 3 == 0 ? 2 : .5,
                              ),
                              right: BorderSide(
                                color: colors.outline,
                                width: i % 9 == 8 ? 2 : 0,
                              ),
                              bottom: BorderSide(
                                color: colors.outline,
                                width: i ~/ 9 == 8 ? 2 : 0,
                              ),
                            ),
                          ),
                          child: Center(
                            child: Text(
                              board[i] == 0 ? '' : '${board[i]}',
                              style: TextStyle(
                                fontWeight: puzzle![i] == 0
                                    ? FontWeight.normal
                                    : FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Wrap(
                spacing: 5,
                children: [
                  for (var n = 1; n <= 9; n++)
                    OutlinedButton(
                      onPressed: ended || ownFinish != null
                          ? null
                          : () => _input(n),
                      child: Text('$n'),
                    ),
                  IconButton(
                    onPressed: ended || ownFinish != null
                        ? null
                        : () => _input(0),
                    icon: const Icon(Icons.backspace_outlined),
                    tooltip: 'erase'.tr,
                  ),
                ],
              ),
              if (ownFinish != null) Text('surface_solved'.tr),
              if (ownFinish != null && peerFinish != null)
                Text(
                  ownFinish == peerFinish
                      ? 'surface_race_draw'.tr
                      : ownFinish! < peerFinish!
                      ? 'surface_race_win'.tr
                      : 'surface_race_loss'.tr,
                ),
            ],
            if (busy || started)
              TextButton(
                onPressed: () => _end('surface_race_closed'),
                child: Text('close'.tr),
              ),
            if (ended && started)
              TextButton(
                onPressed: () => setState(_reset),
                child: Text('newGame'.tr),
              ),
          ],
        ),
      ),
    );
  }
}
