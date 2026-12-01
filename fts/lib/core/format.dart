import 'package:flutter/material.dart';

/// Taille lisible : « 2,4 Mo ».
String fmtSize(int bytes) {
  const units = ['o', 'Ko', 'Mo', 'Go'];
  double s = bytes.toDouble();
  var i = 0;
  while (s >= 1024 && i < units.length - 1) {
    s /= 1024;
    i++;
  }
  final txt = i == 0 ? s.toStringAsFixed(0) : s.toStringAsFixed(s < 10 ? 1 : 0);
  return '${txt.replaceAll('.', ',')} ${units[i]}';
}

/// « à l'instant », « il y a 5 min », « 14:21 », « 28 nov. ».
String fmtAgo(DateTime? d) {
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  if (diff.inSeconds < 60) return "à l'instant";
  if (diff.inMinutes < 60) return 'il y a ${diff.inMinutes} min';
  if (diff.inHours < 24 && DateTime.now().day == d.day) return fmtTime(d);
  return fmtDate(d);
}

String fmtTime(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

const _months = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
String fmtDate(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// En-tête de groupe : « Aujourd'hui », « Hier », « 26 nov. ».
String dayLabel(DateTime d) {
  final now = DateTime.now();
  final a = DateTime(now.year, now.month, now.day);
  final b = DateTime(d.year, d.month, d.day);
  final n = a.difference(b).inDays;
  if (n == 0) return "Aujourd'hui";
  if (n == 1) return 'Hier';
  return fmtDate(d);
}

enum FileKind { image, video, audio, pdf, text, office, archive, other }

String extOf(String name) {
  final i = name.lastIndexOf('.');
  return i > 0 ? name.substring(i + 1).toLowerCase() : '';
}

FileKind kindOf(String name, [String mime = '']) {
  final e = extOf(name);
  final m = mime.toLowerCase();
  if (m.startsWith('image/') || const ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic'].contains(e)) {
    return FileKind.image;
  }
  if (m.startsWith('video/') || const ['mp4', 'mov', 'webm', 'mkv', 'avi', '3gp'].contains(e)) {
    return FileKind.video;
  }
  if (m.startsWith('audio/') || const ['mp3', 'wav', 'm4a', 'aac', 'ogg', 'flac', 'opus', 'amr'].contains(e)) {
    return FileKind.audio;
  }
  if (m == 'application/pdf' || e == 'pdf') return FileKind.pdf;
  if (m.startsWith('text/') ||
      const ['txt', 'md', 'csv', 'json', 'log', 'xml', 'yaml', 'yml', 'ini'].contains(e)) {
    return FileKind.text;
  }
  if (const ['doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'odt', 'ods', 'odp', 'rtf'].contains(e)) {
    return FileKind.office;
  }
  if (const ['zip', 'rar', '7z', 'tar', 'gz', 'apk'].contains(e)) return FileKind.archive;
  return FileKind.other;
}

IconData iconOf(FileKind k) => switch (k) {
      FileKind.image => Icons.image_outlined,
      FileKind.video => Icons.videocam_outlined,
      FileKind.audio => Icons.music_note_outlined,
      FileKind.pdf || FileKind.text || FileKind.office => Icons.description_outlined,
      FileKind.archive => Icons.folder_zip_outlined,
      FileKind.other => Icons.insert_drive_file_outlined,
    };
