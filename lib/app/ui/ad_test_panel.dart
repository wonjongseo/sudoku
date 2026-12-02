import 'package:flutter/material.dart';
import 'package:get/get.dart';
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
            ? 'surface_ad_test_reward_ok'
            : 'surface_ad_test_reward_fail';
      } else {
        await widget.service.start();
        result = widget.service.ready
            ? 'surface_ad_test_sdk_ok'
            : 'surface_ad_test_sdk_fail';
      }
    } catch (_) {
      result = 'surface_ad_test_error';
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
              Row(
                children: [
                  const Icon(Icons.bug_report_outlined, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'surface_ad_test_title'.tr,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                widget.service.ready
                    ? 'surface_ad_test_ready'.tr
                    : 'surface_ad_test_waiting'.tr,
              ),
              const SizedBox(height: 4),
              Text('surface_ad_test_banner'.tr),
              Text('surface_ad_test_rewarded'.tr),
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
                    child: Text('surface_ad_test_reconnect'.tr),
                  ),
                  FilledButton.tonal(
                    onPressed: _busy || !widget.service.ready
                        ? null
                        : () => _run(reward: true),
                    child: Text('surface_ad_test_reward_button'.tr),
                  ),
                ],
              ),
              if (_result != null) ...[
                const SizedBox(height: 8),
                Semantics(liveRegion: true, child: Text(_result!.tr)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
