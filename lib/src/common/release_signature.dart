import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';

/// 发版公钥（RSA-3072，指数 65537）的模数，base64。要写在一行里：发版流程按整行核对它和私钥是不是一对。
const String _releaseModulus =
    'w1hWNsrmIqye1MNcQgkdLRvFe6v7GNbPYqQ9Xw+WlSdkaNnYMCVIqFdfR1qQmL7sVfjKYe0T61OR3RaYBNz82d4r/CvzncnByev9McpYoqaUImOarrjxfJ9FMAzeFVfLDQRVgqOk3GEc3FXbA7L7Mx5MsbVbtTlr3W15bb4iusYTuxce3ja417PI5KV/tN2GHdapxkWKc9mFJvBfk1twYVmxJWymVr8SUgSdegu1Yxo0kIuMZG0+tjMjLkIvz+Miyhfmmp4G616jvhbM0Is4OCSGMUdJWNSoBGXiCqME1E8Q+oz2FhtEnk2N4j+Ukldw0IQ7YKbg8mRFbxI8bvn7nd9j+7oh224hzkJjjWl84CgwjD3g1TRgm1URTU9vMovXZYEYmzYo31nbIj8mfxNGsqjI8BAQooMzHXafLR8vOREVYa5Wt/SZq5ZSZ6MvZzaXl7KuPArZ2GP8pqSrbRVnH3ZVJRle1y99mYxIVxJAUViHYMm7v5Vsu+EiCShDGNof';

/// 发版时用私钥给 SHA256SUMS 签名（见 .github/workflows/release.yml），这里用公钥核对。只在 Windows 上用。
///
/// 算法是 RSA-PSS + SHA-256，盐 32 字节，由系统自带的 bcrypt.dll 验证，不引入第三方密码库。
bool verifyReleaseSums(List<int> content, List<int> signature, {Uint8List? modulus}) {
  final n = modulus ?? base64.decode(_releaseModulus);
  if (n.isEmpty || signature.length != n.length) return false;
  return using((arena) {
    final bcrypt = DynamicLibrary.open('bcrypt.dll');
    final importKeyPair = bcrypt.lookupFunction<_ImportKeyPairNative, _ImportKeyPair>('BCryptImportKeyPair');
    final verifySignature = bcrypt.lookupFunction<_VerifySignatureNative, _VerifySignature>('BCryptVerifySignature');
    final destroyKey = bcrypt.lookupFunction<Int32 Function(Pointer), int Function(Pointer)>('BCryptDestroyKey');

    Pointer<Uint8> copy(List<int> bytes) => arena<Uint8>(bytes.length)..asTypedList(bytes.length).setAll(0, bytes);

    // BCRYPT_RSAKEY_BLOB：头里的数是小端，后面的指数和模数是大端
    const exponent = [1, 0, 1];
    final header = Uint32List.fromList([_rsaPublicMagic, n.length * 8, exponent.length, n.length, 0, 0]);
    final blob = [...header.buffer.asUint8List(), ...exponent, ...n];
    final key = arena<Pointer>();
    final imported = importKeyPair(
      Pointer.fromAddress(_rsaAlgHandle),
      nullptr,
      'RSAPUBLICBLOB'.toNativeUtf16(allocator: arena),
      key,
      copy(blob),
      blob.length,
      0,
    );
    if (imported != 0) throw StateError('BCryptImportKeyPair 失败: ${imported.toUnsigned(32).toRadixString(16)}');

    final hash = sha256.convert(content).bytes;
    final padding = arena<_PssPaddingInfo>();
    padding.ref
      ..algId = 'SHA256'.toNativeUtf16(allocator: arena)
      ..saltLength = hash.length;
    try {
      return verifySignature(
            key.value,
            padding.cast(),
            copy(hash),
            hash.length,
            copy(signature),
            signature.length,
            _padPss,
          ) ==
          0;
    } finally {
      destroyKey(key.value);
    }
  });
}

// 名字和取值见 bcrypt.h
const int _rsaPublicMagic = 0x31415352; // BCRYPT_RSAPUBLIC_MAGIC
const int _rsaAlgHandle = 0xE1; // BCRYPT_RSA_ALG_HANDLE，Windows 10 起
const int _padPss = 8; // BCRYPT_PAD_PSS

final class _PssPaddingInfo extends Struct {
  external Pointer<Utf16> algId;

  @Uint32()
  external int saltLength;
}

typedef _ImportKeyPairNative =
    Int32 Function(Pointer, Pointer, Pointer<Utf16>, Pointer<Pointer>, Pointer<Uint8>, Uint32, Uint32);
typedef _ImportKeyPair = int Function(Pointer, Pointer, Pointer<Utf16>, Pointer<Pointer>, Pointer<Uint8>, int, int);
typedef _VerifySignatureNative =
    Int32 Function(Pointer, Pointer, Pointer<Uint8>, Uint32, Pointer<Uint8>, Uint32, Uint32);
typedef _VerifySignature = int Function(Pointer, Pointer, Pointer<Uint8>, int, Pointer<Uint8>, int, int);
