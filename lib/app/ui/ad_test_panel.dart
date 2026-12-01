import 'package:flutter/material.dart';
import '../services/ads/ad_service.dart';

/// Local developer diagnostics. This never modifies a puzzle or hint balance.
class AdTestPanel extends StatefulWidget {
  const AdTestPanel({required this.service, super.key});

  final AdService service;

  @override
  State<AdTestPanel> createState() => _AdTestPanelState();
}

class _AdTestPanelState extends State<AdTestPanel> {
  bool _busy = false;
  String? _result;

  Future<void> _run({required bool reward}) async {
    if (!AdService.testMode || _busy) return;
    setState(() {
      _busy = true;
      _result = null;
    });
    String result;
    try {
      if (reward) {
        final earned = await widget.service.reward();
        result = earned
            ? '보상 콜백 수신 성공 (실제 게임 보상 없음)'
            : '보상 없음: 광고 로딩 실패 또는 시청 미완료';
      } else {
        await widget.service.start();
        result = widget.service.ready
            ? '테스트 광고 SDK 연결 완료'
            : 'SDK 연결 실패: 네트워크 및 실행 로그 확인';
      }
    } catch (_) {
      result = '테스트 광고 오류: 실행 로그 확인';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!AdService.testMode) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: widget.service,
      builder: (context, _) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.bug_report_outlined, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '광고 테스트 (개발용)',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                widget.service.ready
                    ? 'SDK 연결 완료 · Google 테스트 광고'
                    : 'SDK 연결 대기 중',
              ),
              const SizedBox(height: 4),
              const Text('배너: 화면 하단의 Test Ad 표시를 확인하세요.'),
              const Text('보상형: 아래 버튼으로 즉시 확인할 수 있습니다.'),
              const SizedBox(height: 12),
              if (_busy) const LinearProgressIndicator(),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: _busy || widget.service.ready
                        ? null
                        : () => _run(reward: false),
                    child: const Text('SDK 다시 연결'),
                  ),
                  FilledButton.tonal(
                    onPressed: _busy || !widget.service.ready
                        ? null
                        : () => _run(reward: true),
                    child: const Text('보상형 광고 테스트'),
                  ),
                ],
              ),
              if (_result != null) ...[
                const SizedBox(height: 8),
                Semantics(liveRegion: true, child: Text(_result!)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
