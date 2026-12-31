/// The Dart half of the structured-data boundary (ADR D-11).
///
/// Native allocates a UTF-8, null-terminated JSON string; Dart copies it into
/// a Dart `String` and frees the native memory immediately. `NULL` means the
/// call failed and is never a valid payload — an empty result is `[]` or `{}`.
///
/// Every native call returning a string goes through [consumeNativeString], so
/// the free happens in one place rather than at each call site where it could
/// be forgotten.
library;

import 'dart:convert';
import 'dart:ffi';

import 'native_library.dart';

typedef _FreeNative = Void Function(Pointer<Uint8>);
typedef _FreeDart = void Function(Pointer<Uint8>);

typedef _AllocNative = Pointer<Uint8> Function(Int32);
typedef _AllocDart = Pointer<Uint8> Function(int);

_FreeDart? _free;
_AllocDart? _alloc;

_FreeDart _bindFree() => _free ??= openNativeLibrary()
    .lookupFunction<_FreeNative, _FreeDart>('tabbridge_free_string');

/// Thrown when the native side reports failure or returns something unusable.
class NativeJsonError implements Exception {
  NativeJsonError(this.message);

  final String message;

  @override
  String toString() => 'NativeJsonError: $message';
}

/// Copies a native UTF-8 string into Dart and frees the native memory.
///
/// Always frees, including when decoding throws: the allocation belongs to us
/// the moment the pointer arrives, so an exception must not leak it.
String consumeNativeString(Pointer<Uint8> pointer, {required String context}) {
  if (pointer == nullptr) {
    throw NativeJsonError('$context: native returned NULL (the call failed)');
  }

  try {
    var length = 0;
    while (pointer[length] != 0) {
      length++;
    }
    // asTypedList is a view over native memory, so decode before freeing.
    return utf8.decode(pointer.asTypedList(length));
  } finally {
    _bindFree()(pointer);
  }
}

/// Reads a native JSON payload and decodes it.
///
/// Parse errors name the context, because a malformed payload is a native bug
/// and the message is the only clue about which call produced it.
Object? consumeNativeJson(Pointer<Uint8> pointer, {required String context}) {
  final source = consumeNativeString(pointer, context: context);
  try {
    return jsonDecode(source);
  } on FormatException catch (e) {
    throw NativeJsonError('$context: native returned invalid JSON — $e');
  }
}

/// Reads a native JSON array of objects, the shape every list payload uses.
List<Map<String, Object?>> consumeNativeJsonList(
  Pointer<Uint8> pointer, {
  required String context,
}) {
  final decoded = consumeNativeJson(pointer, context: context);

  if (decoded is! List) {
    throw NativeJsonError(
      '$context: expected a JSON array, got ${decoded.runtimeType}',
    );
  }

  return <Map<String, Object?>>[
    for (final entry in decoded)
      if (entry is Map<String, Object?>)
        entry
      else
        throw NativeJsonError(
          '$context: array holds ${entry.runtimeType}, not objects',
        ),
  ];
}

_AllocDart _bindAlloc() => _alloc ??= openNativeLibrary()
    .lookupFunction<_AllocNative, _AllocDart>('tabbridge_alloc_string');

/// Passes a Dart string into native as UTF-8, and frees it afterwards.
///
/// The inbound half of D-11. Dart has no native allocator — `package:ffi` is
/// deliberately absent — so native allocates, Dart fills, Dart frees. Using
/// one allocator for both directions means nothing can be freed by the wrong
/// one.
///
/// The buffer is valid only for the duration of [action]; the callee must copy
/// anything it keeps.
T withNativeString<T>(String value, T Function(Pointer<Uint8>) action) {
  final bytes = utf8.encode(value);
  final buffer = _bindAlloc()(bytes.length + 1);

  if (buffer == nullptr) {
    throw NativeJsonError('could not allocate ${bytes.length + 1} bytes');
  }

  try {
    for (var i = 0; i < bytes.length; i++) {
      buffer[i] = bytes[i];
    }
    buffer[bytes.length] = 0;
    return action(buffer);
  } finally {
    _bindFree()(buffer);
  }
}
