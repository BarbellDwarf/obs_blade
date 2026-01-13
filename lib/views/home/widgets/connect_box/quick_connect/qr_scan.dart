import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:obs_blade/shared/dialogs/info.dart';
import 'package:obs_blade/shared/general/question_mark_tooltip.dart';
import 'package:obs_blade/shared/overlay/base_progress_indicator.dart';
import 'package:obs_blade/shared/overlay/base_result.dart';
import 'package:obs_blade/utils/modal_handler.dart';

import '../../../../../models/connection.dart';
import '../../../../../shared/general/themed/cupertino_button.dart';
import '../../../../../shared/general/transculent_cupertino_navbar_wrapper.dart';

class QRScan extends StatefulWidget {
  const QRScan({super.key});

  @override
  State<QRScan> createState() => _QRScanState();
}

class _QRScanState extends State<QRScan> {
  final MobileScannerController _controller = MobileScannerController();
  bool? _qrScanState;

  bool _scanLocked = false;

  @override
  void initState() {
    super.initState();
    _controller.start();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleScanData(BarcodeCapture capture) {
    if (!_scanLocked && (_qrScanState == null || !_qrScanState!)) {
      final String? code = capture.barcodes.first.displayValue;
      if (code != null) {
        bool result = code.contains('obsws://');
        if (result != _qrScanState) {
          setState(() {
            _qrScanState = result;
            if (_qrScanState!) {
              _scanLocked = true;
              Future.delayed(const Duration(seconds: 1), () {
                Navigator.of(context).pop(
                  _connectionFromQR(code),
                );
              });
            } else {
              Future.delayed(
                const Duration(seconds: 3),
                () {
                  if (_qrScanState != null && !_qrScanState!) {
                    setState(() => _qrScanState = null);
                  }
                },
              );
            }
          });
        }
      }
    }
  }

  Connection _connectionFromQR(String data) {
    String host = data.split('//')[1].split(':')[0];

    String portAndPW = data.split(':')[2];

    int? port;
    String? pw;

    if (portAndPW.contains('/')) {
      port = int.tryParse(data.split(':')[2].split('/')[0]);

      pw = data.split('//')[1].split('/')[1];
    } else {
      port = int.tryParse(data.split(':')[2]);
    }

    return Connection(host, port, pw);
  }

  @override
  Widget build(BuildContext context) {
    return TransculentCupertinoNavBarWrapper(
      leading: Transform.scale(
        scale: 0.8,
        child: const QuestionMarkTooltip(
            message:
                'You can find the QR code in:\n\nTools -> obs-websocket Settings -> Show Connect Info'),
      ),
      title: 'Quick Connect',
      actions: ThemedCupertinoButton(
        padding: const EdgeInsets.all(0),
        text: 'Close',
        onPressed: () => Navigator.of(context).pop(),
      ),
      customBody: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              alignment: Alignment.center,
              children: [
                BaseProgressIndicator(
                  text: 'Initialising camera...',
                ),
                MobileScanner(
                  controller: _controller,
                  onDetect: _handleScanData,
                ),
              ],
            ),
          ),
          SafeArea(
            child: SizedBox(
              height: MediaQuery.of(context).size.height / 5,
              child: _qrScanState == null
                  ? BaseProgressIndicator(
                      text: 'Waiting for QR code...',
                    )
                  : _qrScanState!
                      ? const BaseResult(
                          icon: BaseResultIcon.Positive,
                          iconColor: CupertinoColors.activeGreen,
                          text: 'Quick connect QR code found!',
                        )
                      : const BaseResult(
                          icon: BaseResultIcon.Negative,
                          iconColor: CupertinoColors.destructiveRed,
                          text: 'Wrong QR code!',
                        ),
            ),
          ),
        ],
      ),
    );
  }
}
