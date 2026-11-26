import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:doc_viewer_app/core/constants/supported_formats.dart';
import 'package:doc_viewer_app/core/services/document_protection_service.dart';
import 'package:doc_viewer_app/core/utils/ole2_cfb_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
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
    case 'MD5':
      return Uint8List.fromList(crypto.md5.convert(data).bytes);
    case 'SHA512':
      return Uint8List.fromList(crypto.sha512.convert(data).bytes);
    case 'SHA1':
    default:
      return Uint8List.fromList(crypto.sha1.convert(data).bytes);
  }
}

Uint8List _encryptAes({
  required Uint8List key,
  required Uint8List? iv,
  required Uint8List plaintext,
  required bool cbc,
}) {
  final aes = pc.AESEngine();
  final pc.BlockCipher cipher = cbc
      ? (pc.CBCBlockCipher(aes)
        ..init(true, pc.ParametersWithIV(pc.KeyParameter(key), iv!)))
      : (pc.ECBBlockCipher(aes)..init(true, pc.KeyParameter(key)));
  const blockSize = 16;
  final aligned = ((plaintext.length + blockSize - 1) ~/ blockSize) * blockSize;
  final input = Uint8List(aligned)..setRange(0, plaintext.length, plaintext);
  final out = Uint8List(aligned);
  for (var off = 0; off < aligned; off += blockSize) {
    cipher.processBlock(input, off, out, off);
  }
  return out;
}

/// Minimal MS-CFB (OLE2 v3, 512-byte sectors) container builder for tests.
Uint8List _buildOle2Container(Map<String, Uint8List> streams) {
  const sectorSize = 512;
  const endOfChain = 0xFFFFFFFE;
  const fatSect = 0xFFFFFFFD;
  const freeSect = 0xFFFFFFFF;

  final paddedStreams = <String, Uint8List>{};
  final streamSectorCounts = <String, int>{};
  var totalDataSectors = 0;

  for (final entry in streams.entries) {
    // Store all stream payloads via regular FAT sectors (>= 4096 cutoff or cutoff=0).
    final sectors =
        entry.value.isEmpty ? 0 : ((entry.value.length + sectorSize - 1) ~/ sectorSize);
    paddedStreams[entry.key] = entry.value;
    streamSectorCounts[entry.key] = sectors;
    totalDataSectors += sectors;
  }

  const dirEntriesPerSector = 4; // 512 / 128
  final dirEntryCount = 1 + streams.length;
  final dirSectorCount =
      (dirEntryCount + dirEntriesPerSector - 1) ~/ dirEntriesPerSector;

  // Compute FAT sector count iteratively.
  var fatSectorCount = 1;
  while ((fatSectorCount * (sectorSize ~/ 4)) <
      fatSectorCount + dirSectorCount + totalDataSectors) {
    fatSectorCount++;
  }

  final totalSectors = fatSectorCount + dirSectorCount + totalDataSectors;
  final fat = List<int>.filled(fatSectorCount * (sectorSize ~/ 4), freeSect);
  for (var i = 0; i < fatSectorCount; i++) {
    fat[i] = fatSect;
  }

  final firstDirSector = fatSectorCount;
  for (var i = 0; i < dirSectorCount; i++) {
    fat[firstDirSector + i] =
        (i + 1 < dirSectorCount) ? firstDirSector + i + 1 : endOfChain;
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
  header.setUint32(0x38, 0, Endian.little); // MiniStream cutoff 0 => use FAT cleanly
  header.setUint32(0x3C, endOfChain, Endian.little);
  header.setUint32(0x44, endOfChain, Endian.little);
  for (var i = 0; i < 109; i++) {
    header.setUint32(0x4C + i * 4, i < fatSectorCount ? i : freeSect, Endian.little);
  }

  void writeDirEntry(
    int idx, {
    required String name,
    required int objectType,
    required int startSector,
    required int size,
  }) {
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

  writeDirEntry(
    0,
    name: 'Root Entry',
    objectType: 5,
    startSector: endOfChain,
    size: 0,
  );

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
    writeDirEntry(
      dirIdx++,
      name: entry.key,
      objectType: 2,
      startSector: start,
      size: payload.length,
    );
  }

  // Write FAT sectors at sectors 0..fatSectorCount-1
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
  const spinCount = 200; // fast deterministic count for test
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
    cbc: true,
  );
  final encVerifierHash = _encryptAes(
    key: derive([0xd7, 0xaa, 0x0f, 0x6d, 0x30, 0x61, 0x34, 0x4e]),
    iv: encKeySalt,
    plaintext: _hash('SHA512', verifierPlain),
    cbc: true,
  );
  final encKeyValue = _encryptAes(
    key: derive([0x14, 0x6e, 0x0b, 0xe7, 0xab, 0xac, 0xd0, 0xd6]),
    iv: encKeySalt,
    plaintext: docKey,
    cbc: true,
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
    final chunk = Uint8List.sublistView(
      plainPayload,
      off,
      min(off + 4096, plainPayload.length),
    );
    pkgBuilder.add(
      _encryptAes(key: docKey, iv: segIv, plaintext: chunk, cbc: true),
    );
  }

  return _buildOle2Container(<String, Uint8List>{
    'EncryptionInfo': info,
    'EncryptedPackage': pkgBuilder.takeBytes(),
  });
}

Uint8List _buildStandardEncryptedOfficeContainer({
  required Uint8List plainPayload,
  required String password,
}) {
  final salt = Uint8List.fromList(List<int>.generate(16, (i) => i + 5));
  final verifierPlain = Uint8List.fromList(List<int>.generate(16, (i) => i + 100));

  var h = _hash('SHA1', [...salt, ..._utf16Le(password)]);
  final loopBuf = Uint8List(4 + h.length);
  for (var i = 0; i < 50000; i++) {
    ByteData.sublistView(loopBuf).setUint32(0, i, Endian.little);
    loopBuf.setRange(4, 4 + h.length, h);
    h = _hash('SHA1', loopBuf);
  }
  final hFinal = _hash('SHA1', [...h, ..._le32(0)]);
  final buf1 = Uint8List(64)..fillRange(0, 64, 0x36);
  for (var i = 0; i < 20; i++) {
    buf1[i] ^= hFinal[i];
  }
  final aesKey = _hash('SHA1', buf1).sublist(0, 16);

  final encVerifier = _encryptAes(
    key: aesKey,
    iv: null,
    plaintext: verifierPlain,
    cbc: false,
  );
  final encVerifierHash = _encryptAes(
    key: aesKey,
    iv: null,
    plaintext: Uint8List(32)..setRange(0, 20, _hash('SHA1', verifierPlain)),
    cbc: false,
  );

  // Header (36 bytes): flags, extra, algId(AES-128=0x660E), hashAlg(SHA1=0x8004), keySize(128)...
  final header = Uint8List(36);
  ByteData.sublistView(header)
    ..setUint32(8, 0x0000660E, Endian.little)
    ..setUint32(12, 0x00008004, Endian.little)
    ..setUint32(16, 128, Endian.little);

  final infoBuilder = BytesBuilder()
    ..add(Uint8List(4)
      ..[0] = 3
      ..[2] = 2) // version 3.2
    ..add(_le32(0x24))
    ..add(_le32(header.length))
    ..add(header)
    ..add(_le32(salt.length))
    ..add(salt)
    ..add(encVerifier)
    ..add(_le32(20))
    ..add(encVerifierHash);

  final encPayload = _encryptAes(
    key: aesKey,
    iv: null,
    plaintext: plainPayload,
    cbc: false,
  );
  final pkg = BytesBuilder()
    ..add(_le64(plainPayload.length))
    ..add(encPayload);

  return _buildOle2Container(<String, Uint8List>{
    'EncryptionInfo': infoBuilder.takeBytes(),
    'EncryptedPackage': pkg.takeBytes(),
  });
}

(Uint8List, Uint8List, Uint8List) _buildStandardRc4Verifier(String password) {
  final salt = Uint8List.fromList(List<int>.generate(16, (i) => i + 7));
  final verifierPlain = Uint8List.fromList(List<int>.generate(16, (i) => i + 33));
  final verifierHash = _hash('MD5', verifierPlain);

  final pw = _utf16Le(password);
  final trunc = _hash('MD5', pw).sublist(0, 5);
  final rep = Uint8List(16 * (5 + salt.length));
  for (var i = 0; i < 16; i++) {
    rep.setRange(i * 21, i * 21 + 5, trunc);
    rep.setRange(i * 21 + 5, i * 21 + 21, salt);
  }
  final hTrunc = _hash('MD5', rep).sublist(0, 5);
  final key = _hash('MD5', [...hTrunc, ..._le32(0)]);

  final rc4 = pc.RC4Engine()..init(true, pc.KeyParameter(key));
  final encVerifier = Uint8List(16);
  final encVerifierHash = Uint8List(16);
  rc4.processBytes(verifierPlain, 0, 16, encVerifier, 0);
  rc4.processBytes(verifierHash, 0, 16, encVerifierHash, 0);
  return (salt, encVerifier, encVerifierHash);
}

void main() {
  const service = DocumentProtectionService();

  group('DocumentProtectionService', () {
    test('reports unprotected for missing, plain text, and unencrypted ZIP documents', () {
      final dir = Directory.systemTemp.createTempSync('doc_prot_plain_');
      addTearDown(() => dir.deleteSync(recursive: true));

      expect(
        service
            .inspectFileSync(p.join(dir.path, 'missing.docx'), DocumentFormat.docx)
            .isProtected,
        isFalse,
      );

      final txtFile = File(p.join(dir.path, 'notes.txt'))
        ..writeAsStringSync('Hello Doc Vault');
      expect(
        service.inspectFileSync(txtFile.path, DocumentFormat.txt).isProtected,
        isFalse,
      );

      final zipFile = File(p.join(dir.path, 'sheet.xlsx'))
        ..writeAsBytesSync(_buildMinimalZipPayload('xl/workbook.xml', '<wb/>'));
      expect(
        service.inspectFileSync(zipFile.path, DocumentFormat.xlsx).isProtected,
        isFalse,
      );
    });

    test('detects and unlocks password-protected ZIP OOXML archives', () async {
      final archive = Archive()
        ..addFile(ArchiveFile.string('word/document.xml', '<w>Secret</w>'));
      final encZip = Uint8List.fromList(
        ZipEncoder(password: 'zip-pass-99').encode(archive),
      );

      final info = service.inspectBytesSync(encZip, DocumentFormat.docx);
      expect(info.isProtected, isTrue);
      expect(info.type, DocumentProtectionType.zipEncrypted);

      final wrong = await service.unlockBytes(
        bytes: encZip,
        format: DocumentFormat.docx,
        password: 'wrong',
      );
      expect(wrong, isA<DocumentUnlockWrongPassword>());

      final right = await service.unlockBytes(
        bytes: encZip,
        format: DocumentFormat.docx,
        password: 'zip-pass-99',
      );
      expect(right, isA<DocumentUnlockSuccess>());
      final plainBytes = (right as DocumentUnlockSuccess).decryptedBytes!;
      expect(service.inspectBytesSync(plainBytes, DocumentFormat.docx).isProtected, isFalse);

      final decoded = ZipDecoder().decodeBytes(plainBytes);
      expect(
        utf8.decode(decoded.findFile('word/document.xml')!.content as List<int>),
        '<w>Secret</w>',
      );
    });

    test('detects and decrypts ECMA-376 Agile encrypted documents (AES-256 + SHA-512)', () async {
      final dir = Directory.systemTemp.createTempSync('doc_prot_agile_');
      addTearDown(() => dir.deleteSync(recursive: true));

      final plainPptx =
          _buildMinimalZipPayload('ppt/slides/slide1.xml', '<slide>Q4</slide>');
      final agileContainer = _buildAgileEncryptedOfficeContainer(
        plainPayload: plainPptx,
        password: 'Agile!Password#2026',
      );
      final file = File(p.join(dir.path, 'deck.pptx'))
        ..writeAsBytesSync(agileContainer);

      final info = service.inspectFileSync(file.path, DocumentFormat.pptx);
      expect(info.isProtected, isTrue);
      expect(info.type, DocumentProtectionType.officeEncryptedContainer);

      final cfb = Ole2CfbReader.fromBytes(agileContainer);
      final rawInfo = cfb.readStream('EncryptionInfo');
      final rawPkg = cfb.readStream('EncryptedPackage');
      expect(rawInfo, isNotNull);
      expect(rawPkg, isNotNull);
      final xmlText = utf8.decode(rawInfo!.sublist(8));
      expect(xmlText, contains('<p:encryptedKey'));

      final right = await service.unlockBytes(
        bytes: agileContainer,
        format: DocumentFormat.pptx,
        password: 'Agile!Password#2026',
      );
      expect(
        right,
        isA<DocumentUnlockSuccess>(),
        reason: 'unlockBytes failed: rawInfoLen=${rawInfo.length}, rawPkgLen=${rawPkg!.length}, '
            'xmlTail=${xmlText.substring(max(0, xmlText.length - 80))}',
      );
      expect((right as DocumentUnlockSuccess).decryptedBytes, plainPptx);

      final wrong = await service.unlockFile(
        filePath: file.path,
        format: DocumentFormat.pptx,
        password: 'bad-password',
      );
      expect(wrong, isA<DocumentUnlockWrongPassword>());

      final rightFile = await service.unlockFile(
        filePath: file.path,
        format: DocumentFormat.pptx,
        password: 'Agile!Password#2026',
      );
      expect(rightFile, isA<DocumentUnlockSuccess>());
      expect((rightFile as DocumentUnlockSuccess).decryptedBytes, plainPptx);
    });

    test('detects and decrypts ECMA-376 Standard encrypted documents (AES-128 + SHA-1)', () async {
      final plainXlsx =
          _buildMinimalZipPayload('xl/workbook.xml', '<workbook>OK</workbook>');
      final standardContainer = _buildStandardEncryptedOfficeContainer(
        plainPayload: plainXlsx,
        password: 'StdPassword1',
      );

      final info = service.inspectBytesSync(standardContainer, DocumentFormat.xlsx);
      expect(info.isProtected, isTrue);
      expect(info.type, DocumentProtectionType.officeEncryptedContainer);

      final wrong = await service.unlockBytes(
        bytes: standardContainer,
        format: DocumentFormat.xlsx,
        password: 'nope',
      );
      expect(wrong, isA<DocumentUnlockWrongPassword>());

      final right = await service.unlockBytes(
        bytes: standardContainer,
        format: DocumentFormat.xlsx,
        password: 'StdPassword1',
      );
      expect(right, isA<DocumentUnlockSuccess>());
      expect((right as DocumentUnlockSuccess).decryptedBytes, plainXlsx);
    });

    test('detects and verifies legacy encrypted .doc, .xls, and .ppt containers', () async {
      final (salt, encVerifier, encVerifierHash) =
          _buildStandardRc4Verifier('Legacy#123');

      // 1. Legacy .doc (fEncrypted + 1Table Standard RC4)
      final wordDoc = Uint8List(32)..[11] = 0x03; // fEncrypted | fWhichTblStm
      final table1 = BytesBuilder()
        ..add(_le32(0x00010001))
        ..add(salt)
        ..add(encVerifier)
        ..add(encVerifierHash);
      final docContainer = _buildOle2Container({
        'WordDocument': wordDoc,
        '1Table': table1.takeBytes(),
      });

      expect(
        service.inspectBytesSync(docContainer, DocumentFormat.doc).type,
        DocumentProtectionType.legacyOfficeEncrypted,
      );
      expect(
        await service.unlockBytes(
          bytes: docContainer,
          format: DocumentFormat.doc,
          password: 'wrong',
        ),
        isA<DocumentUnlockWrongPassword>(),
      );
      expect(
        await service.unlockBytes(
          bytes: docContainer,
          format: DocumentFormat.doc,
          password: 'Legacy#123',
        ),
        isA<DocumentUnlockSuccess>(),
      );

      // 2. Legacy .xls (Workbook BOF + FILEPASS Standard RC4)
      final filePassBody = BytesBuilder()
        ..add([0x01, 0x00]) // encryptionType = RC4
        ..add(_le32(0x00010001))
        ..add(salt)
        ..add(encVerifier)
        ..add(encVerifierHash);
      final fpBytes = filePassBody.takeBytes();
      final wb = BytesBuilder()
        ..add([0x09, 0x08, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00]) // BOF
        ..add([0x2F, 0x00, fpBytes.length & 0xff, (fpBytes.length >> 8) & 0xff])
        ..add(fpBytes);
      final xlsContainer = _buildOle2Container({'Workbook': wb.takeBytes()});

      expect(
        service.inspectBytesSync(xlsContainer, DocumentFormat.xls).type,
        DocumentProtectionType.legacyOfficeEncrypted,
      );
      expect(
        await service.unlockBytes(
          bytes: xlsContainer,
          format: DocumentFormat.xls,
          password: 'Legacy#123',
        ),
        isA<DocumentUnlockSuccess>(),
      );

      // 3. Legacy .ppt (EncryptedSummary -> unsupported cipher guidance)
      final pptContainer = _buildOle2Container({
        'PowerPoint Document': Uint8List(16),
        'EncryptedSummary': Uint8List(16),
      });
      expect(
        service.inspectBytesSync(pptContainer, DocumentFormat.ppt).type,
        DocumentProtectionType.legacyOfficeEncrypted,
      );
      expect(
        await service.unlockBytes(
          bytes: pptContainer,
          format: DocumentFormat.ppt,
          password: 'any',
        ),
        isA<DocumentUnlockUnsupportedCipher>(),
      );
    });
  });
}
