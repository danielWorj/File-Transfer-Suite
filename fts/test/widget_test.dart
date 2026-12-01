import 'package:flutter_test/flutter_test.dart';
import 'package:fts_mobile/core/api.dart';
import 'package:fts_mobile/core/format.dart';

void main() {
  test('fmtSize', () {
    expect(fmtSize(512), '512 o');
    expect(fmtSize(2516582), '2,4 Mo');
  });

  test('kindOf', () {
    expect(kindOf('photo.JPG'), FileKind.image);
    expect(kindOf('rapport.pdf'), FileKind.pdf);
    expect(kindOf('contrat.docx'), FileKind.office);
    expect(kindOf('clip', 'video/mp4'), FileKind.video);
  });

  test('TransferFile.fromJson lit le format du serveur', () {
    final f = TransferFile.fromJson({
      'id': 'abc',
      'name': 'a.txt',
      'size': 7,
      'mime_type': 'text/plain',
      'direction': 'pc-to-mobile',
      'uploaded_at': '2026-12-01T00:11:44.296724+00:00',
      'source': '',
    });
    expect(f.fromPc, isTrue);
    expect(f.size, 7);
    expect(f.uploadedAt, isNotNull);
  });
}
