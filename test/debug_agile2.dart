// Debug script 2: trace actual service using the OLE2 container
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:doc_viewer_app/core/constants/supported_formats.dart';
import 'package:doc_viewer_app/core/services/document_protection_service.dart';
import 'package:doc_viewer_app/core/utils/ole2_cfb_reader.dart';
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

Uint8List _le64(int value) {
  final out = Uint8List(8);
  ByteData.sublistView(out).setUint64(0, value, Endian.little);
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

Uint8List _buildOle2Container(Map<String, Uint8List> streams) {
  const sectorSize = 512;
  const endOfChain = 0xFFFFFFFE;
  const fatSect = 0xFFFFFFFD;
  const freeSect = 0xFFFFFFFF;

  final paddedStreams = <String, Uint8List>{};
  final streamSectorCounts = <String, int>{};
  var totalDataSectors = 0;

  for (final entry in streams.entries) {
    final sectors = entry.value.isEmpty ? 0 : ((entry.value.length + sectorSize - 1) ~/ sectorSize);
    paddedStreams[entry.key] = entry.value;
    streamSectorCounts[entry.key] = sectors;
    totalDataSectors += sectors;
  }

  const dirEntriesPerSector = 4;
  final dirEntryCount = 1 + streams.length;
  final dirSectorCount = (dirEntryCount + dirEntriesPerSector - 1) ~/ dirEntriesPerSector;

  var fatSectorCount = 1;
  while ((fatSectorCount * (sectorSize ~/ 4)) < fatSectorCount + dirSectorCount + totalDataSectors) {
    fatSectorCount++;
  }

  final totalSectors = fatSectorCount + dirSectorCount + totalDataSectors;
  final fat = List<int>.filled(fatSectorCount * (sectorSize ~/ 4), freeSect);
  for (var i = 0; i < fatSectorCount; i++) {
    fat[i] = fatSect;
  }

  final firstDirSector = fatSectorCount;
  for (var i = 0; i < dirSectorCount; i++) {
    fat[firstDirSector + i] = (i + 1 < dirSectorCount) ? firstDirSector + i + 1 : endOfChain;
  }

  final out = Uint8List((1 + totalSectors) * sectorSize);
  final header = ByteData.sublistView(out, 0, sectorSize);
  out.setRange(0, 8, Ole2CfbReader.magicBytes);
  header.setUint16(0x18, 0x003E, Endian.little);
  header.setUint16(0x1A, 0x0003, Endian.little);
  header.setUint16(0x1C, 0xFFFE, Endian.little);
  header.setUint16(0x1E, 9, Endian.little);
  header.setUint16(0x20, 6, Endian.little);
  header.setUint32(0x2C, fatSectorCount, Endian.little);
  header.setUint32(0x30, firstDirSector, Endian.little);
  header.setUint32(0x38, 0, Endian.little);
  header.setUint32(0x3C, endOfChain, Endian.little);
  header.setUint32(0x44, endOfChain, Endian.little);
  for (var i = 0; i < 109; i++) {
    header.setUint32(0x4C + i * 4, i < fatSectorCount ? i : freeSect, Endian.little);
  }

  void writeDirEntry(int idx, {required String name, required int objectType, required int startSector, required int size}) {
    final sectorIdx = firstDirSector + (idx ~/ dirEntriesPerSector);
    final offset = (1 + sectorIdx) * sectorSize + (idx % dirEntriesPerSector) * 128;
    final view = ByteData.sublistView(out, offset, offset + 128);
    final nameBytes = _utf16Le(name);
    final copyLen = min(nameBytes.length, 62);
    out.setRange(offset, offset + copyLen, nameBytes);
    view.setUint16(0x40, copyLen + 2, Endian.little);
    view.setUint8(0x42, objectType);
    view.setUint32(0x74, startSector, Endian.little);
    view.setUint32(0x78, size, Endian.little);
  }

  writeDirEntry(0, name: 'Root Entry', objectType: 5, startSector: endOfChain, size: 0);

  var nextDataSector = firstDirSector + dirSectorCount;
  var dirIdx = 1;
  for (final entry in streams.entries) {
    final payload = paddedStreams[entry.key]!;
    final count = streamSectorCounts[entry.key]!;
    final start = count == 0 ? endOfChain : nextDataSector;
    if (count > 0) {
      for (var s = 0; s < count; s++) {
        final cur = nextDataSector + s;
        fat[cur] = (s + 1 < count) ? cur + 1 : endOfChain;
        final srcOff = s * sectorSize;
        final copyLen = min(sectorSize, payload.length - srcOff);
        final dstOff = (1 + cur) * sectorSize;
        out.setRange(dstOff, dstOff + copyLen, payload, srcOff);
      }
      nextDataSector += count;
    }
    writeDirEntry(dirIdx++, name: entry.key, objectType: 2, startSector: start, size: payload.length);
  }

  for (var f = 0; f < fatSectorCount; f++) {
    final fatOff = (1 + f) * sectorSize;
    final view = ByteData.sublistView(out, fatOff, fatOff + sectorSize);
    for (var i = 0; i < sectorSize ~/ 4; i++) {
      view.setUint32(i * 4, fat[f * (sectorSize ~/ 4) + i], Endian.little);
    }
  }

  return out;
}

Uint8List _buildMinimalZipPayload(String entryName, String text) {
  final archive = Archive()..addFile(ArchiveFile.string(entryName, text));
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Uint8List _buildAgileEncryptedOfficeContainer({
  required Uint8List plainPayload,
  required String password,
}) {
  const spinCount = 200;
  final keyDataSalt = Uint8List.fromList(List<int>.generate(16, (i) => i + 1));
  final encKeySalt = Uint8List.fromList(List<int>.generate(16, (i) => i + 21));
  final verifierPlain = Uint8List.fromList(List<int>.generate(16, (i) => i + 41));
  final docKey = Uint8List.fromList(List<int>.generate(32, (i) => i + 61));

  var h = _hash('SHA512', [...encKeySalt, ..._utf16Le(password)]);
  for (var i = 0; i < spinCount; i++) {
    h = _hash('SHA512', [..._le32(i), ...h]);
  }

  Uint8List derive(List<int> blockKey) =>
      _hash('SHA512', [...h, ...blockKey]).sublist(0, 32);

  final encVerifierInput = _encryptAes(
    key: derive([0xfe, 0xa7, 0xd2, 0x76, 0x3b, 0x4b, 0x9e, 0x79]),
    iv: encKeySalt,
    plaintext: verifierPlain,
  );
  final encVerifierHash = _encryptAes(
    key: derive([0xd7, 0xaa, 0x0f, 0x6d, 0x30, 0x61, 0x34, 0x4e]),
    iv: encKeySalt,
    plaintext: _hash('SHA512', verifierPlain),
  );
  final encKeyValue = _encryptAes(
    key: derive([0x14, 0x6e, 0x0b, 0xe7, 0xab, 0xac, 0xd0, 0xd6]),
    iv: encKeySalt,
    plaintext: docKey,
  );

  final xml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<encryption xmlns="http://schemas.microsoft.com/office/2006/encryption"
            xmlns:p="http://schemas.microsoft.com/office/2006/keyEncryptor/password">
  <keyData saltSize="16" blockSize="16" keyBits="256" hashSize="64"
           cipherAlgorithm="AES" cipherChaining="ChainingModeCBC"
           hashAlgorithm="SHA512" saltValue="${base64.encode(keyDataSalt)}"/>
  <keyEncryptors>
    <keyEncryptor uri="http://schemas.microsoft.com/office/2006/keyEncryptor/password">
      <p:encryptedKey spinCount="$spinCount" saltSize="16" blockSize="16"
                      keyBits="256" hashSize="64" cipherAlgorithm="AES"
                      cipherChaining="ChainingModeCBC" hashAlgorithm="SHA512"
                      saltValue="${base64.encode(encKeySalt)}"
                      encryptedVerifierHashInput="${base64.encode(encVerifierInput)}"
                      encryptedVerifierHashValue="${base64.encode(encVerifierHash)}"
                      encryptedKeyValue="${base64.encode(encKeyValue)}"/>
    </keyEncryptor>
  </keyEncryptors>
</encryption>''';

  final xmlBytes = utf8.encode(xml);
  final info = Uint8List(8 + xmlBytes.length);
  ByteData.sublistView(info)
    ..setUint16(0, 4, Endian.little)
    ..setUint16(2, 4, Endian.little)
    ..setUint32(4, 0x40, Endian.little);
  info.setRange(8, info.length, xmlBytes);

  final pkgBuilder = BytesBuilder()..add(_le64(plainPayload.length));
  for (var seg = 0, off = 0; off < plainPayload.length; seg++, off += 4096) {
    final segIv = _hash('SHA512', [...keyDataSalt, ..._le32(seg)]).sublist(0, 16);
    final chunk = Uint8List.sublistView(plainPayload, off, min(off + 4096, plainPayload.length));
    pkgBuilder.add(_encryptAes(key: docKey, iv: Uint8List.fromList(segIv), plaintext: chunk));
  }

  return _buildOle2Container(<String, Uint8List>{
    'EncryptionInfo': info,
    'EncryptedPackage': pkgBuilder.takeBytes(),
  });
}

String hexStr(List<int> b, [int maxLen = 16]) =>
    b.take(maxLen).map((e) => e.toRadixString(16).padLeft(2, '0')).join(' ');

void main() async {
  const service = DocumentProtectionService();
  const password = 'Agile!Password#2026';

  final plainPptx = _buildMinimalZipPayload('ppt/slides/slide1.xml', '<slide>Q4</slide>');
  final container = _buildAgileEncryptedOfficeContainer(
    plainPayload: plainPptx,
    password: password,
  );

  print('Container size: ${container.length}');

  final cfb = Ole2CfbReader.fromBytes(container);
  final rawInfo = cfb.readStream('EncryptionInfo');
  final rawPkg = cfb.readStream('EncryptedPackage');
  print('rawInfo length: ${rawInfo?.length}');
  print('rawPkg length: ${rawPkg?.length}');

  if (rawInfo != null) {
    final xmlText = utf8.decode(rawInfo.sublist(8));
    print('XML contains p:encryptedKey: ${xmlText.contains('p:encryptedKey')}');
    print('XML first 100 chars: ${xmlText.substring(0, min(100, xmlText.length))}');
  }

  print('\nTesting unlockBytes...');
  final result = await service.unlockBytes(
    bytes: container,
    format: DocumentFormat.pptx,
    password: password,
  );
  print('Result type: ${result.runtimeType}');
  if (result is DocumentUnlockSuccess) {
    print('SUCCESS! Decrypted bytes length: ${result.decryptedBytes?.length}');
    print('Matches original: ${result.decryptedBytes?.length == plainPptx.length}');
  } else if (result is DocumentUnlockWrongPassword) {
    print('WRONG PASSWORD returned!');
  }
}
