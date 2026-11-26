// Debug script to trace Agile encryption/decryption
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:pointycastle/export.dart' as pc;

Uint8List _utf16Le(String s) {
  final units = s.codeUnits;
  final out = Uint8List(units.length * 2);
  final bd = ByteData.sublistView(out);
  for (var i = 0; i < units.length; i++) {
    bd.setUint16(i * 2, units[i], Endian.little);
  }
  return out;
}

Uint8List _le32(int value) {
  final out = Uint8List(4);
  ByteData.sublistView(out).setUint32(0, value, Endian.little);
  return out;
}

Uint8List _hash(String alg, List<int> data) {
  switch (alg) {
    case 'SHA512':
      return Uint8List.fromList(crypto.sha512.convert(data).bytes);
    default:
      return Uint8List.fromList(crypto.sha1.convert(data).bytes);
  }
}

Uint8List _encryptAes({
  required Uint8List key,
  required Uint8List iv,
  required Uint8List plaintext,
}) {
  final aes = pc.AESEngine();
  final cipher = pc.CBCBlockCipher(aes)
    ..init(true, pc.ParametersWithIV(pc.KeyParameter(key), iv));
  const blockSize = 16;
  final aligned = ((plaintext.length + blockSize - 1) ~/ blockSize) * blockSize;
  final input = Uint8List(aligned)..setRange(0, plaintext.length, plaintext);
  final out = Uint8List(aligned);
  for (var off = 0; off < aligned; off += blockSize) {
    cipher.processBlock(input, off, out, off);
  }
  return out;
}

Uint8List _decryptAes({
  required Uint8List key,
  required Uint8List iv,
  required Uint8List ciphertext,
}) {
  final aes = pc.AESEngine();
  final cipher = pc.CBCBlockCipher(aes)
    ..init(false, pc.ParametersWithIV(pc.KeyParameter(key), iv));
  const blockSize = 16;
  final aligned = ((ciphertext.length + blockSize - 1) ~/ blockSize) * blockSize;
  final out = Uint8List(aligned);
  for (var off = 0; off < aligned; off += blockSize) {
    cipher.processBlock(ciphertext, off, out, off);
  }
  return out;
}

Uint8List _fitLength(Uint8List source, int length, {required int padByte}) {
  if (source.length == length) return source;
  if (source.length > length) {
    return Uint8List.fromList(Uint8List.sublistView(source, 0, length));
  }
  return Uint8List(length)
    ..setRange(0, source.length, source)
    ..fillRange(source.length, length, padByte);
}

String hexStr(List<int> b, [int maxLen = 16]) =>
    b.take(maxLen).map((e) => e.toRadixString(16).padLeft(2, '0')).join(' ');

void main() {
  const password = 'Agile!Password#2026';
  const spinCount = 200;
  final encKeySalt = Uint8List.fromList(List<int>.generate(16, (i) => i + 21));
  final verifierPlain = Uint8List.fromList(List<int>.generate(16, (i) => i + 41));
  const encKeyBits = 256;
  const encKeyBlockSize = 16;

  // TEST builder computes spin hash
  var hTest = _hash('SHA512', [...encKeySalt, ..._utf16Le(password)]);
  for (var i = 0; i < spinCount; i++) {
    hTest = _hash('SHA512', [..._le32(i), ...hTest]);
  }
  print('Test spin hash (first 16): ${hexStr(hTest)}');

  // SERVICE computes spin hash
  final pwBytes = _utf16Le(password);
  final initial = Uint8List(encKeySalt.length + pwBytes.length)
    ..setRange(0, encKeySalt.length, encKeySalt)
    ..setRange(encKeySalt.length, encKeySalt.length + pwBytes.length, pwBytes);
  var hSvc = _hash('SHA512', initial);
  final roundInput = Uint8List(4 + hSvc.length);
  final roundView = ByteData.sublistView(roundInput);
  for (var i = 0; i < spinCount; i++) {
    roundView.setUint32(0, i, Endian.little);
    roundInput.setRange(4, 4 + hSvc.length, hSvc);
    hSvc = _hash('SHA512', roundInput);
  }
  print('Svc  spin hash (first 16): ${hexStr(hSvc)}');
  print('Hashes match: ${hexStr(hTest) == hexStr(hSvc)}');

  // Derive keys (TEST)
  Uint8List testDerive(List<int> blockKey) =>
      _hash('SHA512', [...hTest, ...blockKey]).sublist(0, 32);

  // Derive keys (SERVICE)
  Uint8List svcDerive(List<int> blockKey) {
    final input = Uint8List(hSvc.length + blockKey.length)
      ..setRange(0, hSvc.length, hSvc)
      ..setRange(hSvc.length, hSvc.length + blockKey.length, blockKey);
    final digest = _hash('SHA512', input);
    return _fitLength(digest, encKeyBits ~/ 8, padByte: 0x36);
  }

  final testInputKey = testDerive([0xfe, 0xa7, 0xd2, 0x76, 0x3b, 0x4b, 0x9e, 0x79]);
  final svcInputKey = svcDerive([0xfe, 0xa7, 0xd2, 0x76, 0x3b, 0x4b, 0x9e, 0x79]);
  print('\nTest input key (first 16): ${hexStr(testInputKey)}');
  print('Svc  input key (first 16): ${hexStr(svcInputKey)}');
  print('Input keys match: ${hexStr(testInputKey) == hexStr(svcInputKey)}');

  final testHashKey = testDerive([0xd7, 0xaa, 0x0f, 0x6d, 0x30, 0x61, 0x34, 0x4e]);
  final svcHashKey = svcDerive([0xd7, 0xaa, 0x0f, 0x6d, 0x30, 0x61, 0x34, 0x4e]);
  print('\nTest hash key (first 16): ${hexStr(testHashKey)}');
  print('Svc  hash key (first 16): ${hexStr(svcHashKey)}');
  print('Hash keys match: ${hexStr(testHashKey) == hexStr(svcHashKey)}');

  // IV
  final testIv = encKeySalt; // Test uses encKeySalt directly
  final svcIv = _fitLength(encKeySalt, encKeyBlockSize, padByte: 0x36);
  print('\nTest IV: ${hexStr(testIv)}');
  print('Svc  IV: ${hexStr(svcIv)}');
  print('IVs match: ${hexStr(testIv) == hexStr(svcIv)}');

  // Encrypt verifier input (TEST)
  final encVerifierInput = _encryptAes(
    key: testInputKey,
    iv: testIv,
    plaintext: verifierPlain,
  );

  // Decrypt verifier input (SERVICE)  
  final decryptedVerifierInput = _decryptAes(
    key: svcInputKey,
    iv: svcIv,
    ciphertext: encVerifierInput,
  );
  print('\nOriginal verifier plain: ${hexStr(verifierPlain)}');
  print('Decrypted verifier input: ${hexStr(decryptedVerifierInput)}');
  print('Decryption match: ${hexStr(verifierPlain) == hexStr(decryptedVerifierInput)}');

  // Hash of verifier (TEST produces this as encVerifierHash plaintext)
  final verifierHashPlain = _hash('SHA512', verifierPlain);
  final encVerifierHash = _encryptAes(
    key: testHashKey,
    iv: testIv,
    plaintext: verifierHashPlain,
  );

  // Service decrypts hash
  final decryptedVerifierHash = _decryptAes(
    key: svcHashKey,
    iv: svcIv,
    ciphertext: encVerifierHash,
  );
  print('\nExpected verifier hash (first 16): ${hexStr(verifierHashPlain)}');
  print('Decrypted verifier hash (first 16): ${hexStr(decryptedVerifierHash)}');
  print('Hash decryption match: ${hexStr(verifierHashPlain) == hexStr(decryptedVerifierHash)}');

  // The actual check the SERVICE does
  final saltLen = min(encKeySalt.length, decryptedVerifierInput.length);
  print('\nsaltLen = $saltLen');
  final actualHash = _hash('SHA512', Uint8List.sublistView(decryptedVerifierInput, 0, saltLen));
  print('actualHash (hash of decryptedVerifierInput[0..saltLen]): ${hexStr(actualHash)}');
  
  final actualHash16 = _hash('SHA512', Uint8List.sublistView(decryptedVerifierInput, 0, 16));
  print('actualHash16 (hash of decryptedVerifierInput[0..16]):    ${hexStr(actualHash16)}');
  
  print('expected hash:                                           ${hexStr(verifierHashPlain)}');
  print('decryptedVerifierHash:                                   ${hexStr(decryptedVerifierHash)}');
  
  const encKeyHashSize = 64;
  final expectedHashPrefix = Uint8List.sublistView(
    decryptedVerifierHash, 0, min(encKeyHashSize, decryptedVerifierHash.length));
  print('\nAre they equal (saltLen check)? ${hexStr(actualHash) == hexStr(expectedHashPrefix)}');
  print('Are they equal (16 byte check)? ${hexStr(actualHash16) == hexStr(expectedHashPrefix)}');
}
