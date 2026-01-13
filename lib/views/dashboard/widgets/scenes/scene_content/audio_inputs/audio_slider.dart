import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

import '../../../../../../stores/shared/network.dart';
import '../../../../../../types/classes/api/input.dart';
import '../../../../../../types/enums/request_type.dart';
import '../../../../../../utils/network_helper.dart';

class AudioSlider extends StatelessWidget {
  final Input input;

  const AudioSlider({
    Key? key,
    required this.input,
  }) : super(key: key);

  double _transformMulToLevel(double mul) {
    double level = 0.33 * (log(mul) / log(10)) + 1;
    return level < 0
        ? 0
        : level > 1
            ? 1
            : level;
  }

  // OBS fader range is roughly -60 dB to +26 dB. Default to 0 dB when unknown.
  static const double _dbMin = -60.0;
  static const double _dbMax = 26.0;

  double _currentDb() {
    if (input.inputVolumeDb != null) return input.inputVolumeDb!;
    final mul = input.inputVolumeMul;
    if (mul == null || mul <= 0) return 0.0;
    return 20 * log(mul) / ln10;
  }

  double _clampDb(double db) => db.clamp(_dbMin, _dbMax);

  @override
  Widget build(BuildContext context) {
    NetworkStore networkStore = GetIt.instance<NetworkStore>();

    final dbValue = _clampDb(_currentDb());

    return Padding(
      padding: const EdgeInsets.only(left: 12.0, right: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            this.input.inputName != null ? this.input.inputName! : '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 12.0),
          Padding(
            padding: const EdgeInsets.only(right: 16.0),
            child: LayoutBuilder(
              builder: (_, constraints) => Stack(
                children: [
                  Container(
                    height: 4,
                    width: double.infinity,
                    color: Theme.of(context).disabledColor,
                  ),
                  if (this.input.inputLevelsMul != null &&
                      this.input.inputLevelsMul!.isNotEmpty &&
                      this.input.inputLevelsMul!.first.current! > 0)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 50),
                      height: 4,
                      width: constraints.maxWidth *
                          _transformMulToLevel(
                              this.input.inputLevelsMul!.first.current!),
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  if (this.input.inputLevelsMul != null &&
                      this.input.inputLevelsMul!.isNotEmpty &&
                      this.input.inputLevelsMul!.first.average! > 0)
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 200),
                      left: constraints.maxWidth *
                          _transformMulToLevel(
                              this.input.inputLevelsMul!.first.average!),
                      child: Container(
                        height: 4,
                        width: 2,
                        color: Colors.black,
                      ),
                    ),
                ],
              ),
            ),
          ),
          Row(
            children: [
              IconButton(
                icon: Icon(
                  (this.input.inputMuted ?? true)
                      ? Icons.volume_off
                      : Icons.volume_up,
                  color: (this.input.inputMuted ?? true)
                      ? CupertinoColors.destructiveRed
                      : Theme.of(context).buttonTheme.colorScheme!.primary,
                ),
                padding: const EdgeInsets.all(0.0),
                onPressed: () => NetworkHelper.makeRequest(
                    networkStore.activeSession!.socket,
                    RequestType.SetInputMute, {
                  'inputName': this.input.inputName,
                  'inputMuted': !(this.input.inputMuted ?? true)
                }),
              ),
              Expanded(
                child: Slider(
                  min: _dbMin,
                  max: _dbMax,
                  value: dbValue,
                  activeColor:
                      Theme.of(context).buttonTheme.colorScheme!.secondary,
                  onChanged: (db) => NetworkHelper.makeRequest(
                      networkStore.activeSession!.socket,
                      RequestType.SetInputVolume, {
                    'inputName': this.input.inputName,
                    'inputVolumeDb': db,
                  }),
                ),
              ),
              Container(
                width: 48.0,
                padding: const EdgeInsets.only(right: 12.0),
                alignment: Alignment.center,
                child: Text('${dbValue.toStringAsFixed(1)} dB'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
