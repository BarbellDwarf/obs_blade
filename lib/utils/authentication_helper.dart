import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:obs_blade/types/classes/session.dart';

import '../models/connection.dart';
import '../types/enums/web_socket_codes/web_socket_op_code.dart';

class AuthenticationHelper {
  /// This is the content of the auth field which is needed to correctly
  /// authenticate with the OBS WebSocket if a password has been set
  static String _getAuthRequestContent(Connection connection) {
    String secretString = '${connection.pw}${connection.salt}';
    Digest secretHash = sha256.convert(utf8.encode(secretString));
    String secret = const Base64Codec().encode(secretHash.bytes);

    String authResponseString = '$secret${connection.challenge}';
    Digest authResponseHash = sha256.convert(utf8.encode(authResponseString));
    String authResponse = const Base64Codec().encode(authResponseHash.bytes);

    return authResponse;
  }

  static void identify(Session activeSession) {
    activeSession.socket.sink.add(
      jsonEncode(
        {
          'op': WebSocketOpCode.Identify.identifier,
          'd': {
            'rpcVersion': 1,
            'authentication': AuthenticationHelper._getAuthRequestContent(
                activeSession.connection),
            /// Event subscription bitmask for obs-websocket v5.x
            /// 
            /// Value: 67583 = 2047 (all standard events) + 65536 (InputVolumeMeters)
            /// 
            /// Standard event categories (bits 0-10, value 2047):
            /// - General (1), Config (2), Scenes (4), Inputs (8), Transitions (16)
            /// - Filters (32), Outputs (64), SceneItems (128), MediaInputs (256)
            /// - Vendors (512), UI (1024)
            /// 
            /// High-volume events (explicitly included):
            /// - InputVolumeMeters (bit 16, value 65536): Volume levels every 50ms
            /// 
            /// Note: High-volume events are NOT included in the standard 2047 value
            /// and must be explicitly added to receive real-time audio level updates.
            'eventSubscriptions': 67583
          }
        },
      ),
    );
  }
}
