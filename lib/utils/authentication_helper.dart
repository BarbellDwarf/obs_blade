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
            /// Standard event categories (bits 0-10, sum to 2047):
            /// - Bit 0 (2^0 = 1): General
            /// - Bit 1 (2^1 = 2): Config
            /// - Bit 2 (2^2 = 4): Scenes
            /// - Bit 3 (2^3 = 8): Inputs
            /// - Bit 4 (2^4 = 16): Transitions
            /// - Bit 5 (2^5 = 32): Filters
            /// - Bit 6 (2^6 = 64): Outputs
            /// - Bit 7 (2^7 = 128): SceneItems
            /// - Bit 8 (2^8 = 256): MediaInputs
            /// - Bit 9 (2^9 = 512): Vendors
            /// - Bit 10 (2^10 = 1024): UI
            /// 
            /// High-volume events (explicitly included):
            /// - Bit 16 (2^16 = 65536): InputVolumeMeters - Volume levels every 50ms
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
