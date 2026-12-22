import 'dart:convert';
import 'dart:math';

import '../utils/digit_formatter.dart';

/// Offline salted PIN digest helper so fallback 4-digit PINs are never saved
/// in plaintext inside local storage.
abstract final class PinHasher {
  static final Random _secureRandom = Random.secure();

  /// Generates a random 16-byte hex salt.
  static String generateSalt() {
    final bytes = List<int>.generate(16, (_) => _secureRandom.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static const String _v2Prefix = 'v2:';
  static const int _v1Rounds = 512;
  static const int _v2Rounds = 4096;

  /// Normalizes digits (Persian/Arabic -> ASCII) and derives a hardened salted
  /// `v2:` 256-bit hex digest bound to [salt].
  static String hashPin(String pin, String salt) {
    final digest = _deriveDigest(pin, salt, version: 'v2', rounds: _v2Rounds);
    return '$_v2Prefix$digest';
  }

  /// Legacy v1 hash computation kept solely to verify pre-Phase-4 stored PINs.
  static String hashPinLegacyV1(String pin, String salt) {
    return _deriveDigest(pin, salt, version: 'v1', rounds: _v1Rounds);
  }

  static String _deriveDigest(
    String pin,
    String salt, {
    required String version,
    required int rounds,
  }) {
    final normalizedPin = toEnglishDigits(pin.trim());
    final input = utf8.encode('sms_manager.pin.$version:$salt:$normalizedPin');

    var state = <int>[
      0x9E3779B9,
      0x7F4A7C15,
      0xF39CC060,
      0x517CC1B7,
      0x27220A95,
      0x85EBCA6B,
      0xC2B2AE35,
      0x165667B1,
    ];

    for (var round = 0; round < rounds; round++) {
      for (var i = 0; i < input.length; i++) {
        final idx = (i + round) & 7;
        final next = (idx + 1) & 7;
        var mixed = (state[idx] ^ (input[i] + round * 31)) & 0xFFFFFFFF;
        mixed = ((mixed << 13) | (mixed >> 19)) & 0xFFFFFFFF;
        mixed = (mixed * 0x45D9F3B + state[next]) & 0xFFFFFFFF;
        state[idx] = mixed;
        state[next] =
            ((state[next] ^ (mixed >> 7)) + 0x27D4EB2D) & 0xFFFFFFFF;
      }
      // Cross-lane diffusion pass per round.
      for (var lane = 0; lane < 8; lane++) {
        final prev = state[(lane + 7) & 7];
        state[lane] =
            ((state[lane] ^ ((prev << 5) | (prev >> 27))) + lane + round) &
                0xFFFFFFFF;
      }
    }

    return state.map((w) => w.toRadixString(16).padLeft(8, '0')).join();
  }

  /// Returns `true` if [pin] matches [expectedHash] for [salt] in constant time
  /// (supports both hardened `v2:` digests and legacy v1 digests).
  static bool verifyPin(String pin, String salt, String expectedHash) {
    final candidate = expectedHash.startsWith(_v2Prefix)
        ? hashPin(pin, salt)
        : hashPinLegacyV1(pin, salt);
    if (candidate.length != expectedHash.length) return false;
    var diff = 0;
    for (var i = 0; i < candidate.length; i++) {
      diff |= candidate.codeUnitAt(i) ^ expectedHash.codeUnitAt(i);
    }
    return diff == 0;
  }
}
