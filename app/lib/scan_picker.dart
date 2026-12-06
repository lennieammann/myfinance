import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'widgets.dart';

/// Quittung oder Rechnung wählen: Foto aufnehmen, Bild aus der Galerie oder PDF-Datei.
Future<(List<int>, String)?> pickScanFile(BuildContext context) async {
  final source = await pickFrom<String>(context, 'Quittung oder Rechnung', const [
    PickOption('camera', 'Foto aufnehmen', subtitle: 'Quittung flach hinlegen, gut beleuchtet, ganz im Bild'),
    PickOption('gallery', 'Bild auswählen'),
    PickOption('pdf', 'PDF-Datei auswählen', subtitle: 'z. B. Rechnung aus dem Mail'),
  ]);
  if (source == null) return null;
  try {
    if (source == 'pdf') {
      final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
      if (files.isEmpty) return null;
      final f = files.first;
      return (List<int>.from(await f.readAsBytes()), f.name.isEmpty ? 'dokument.pdf' : f.name);
    }
    final img = await ImagePicker().pickImage(
      source: source == 'camera' ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 2400,
      imageQuality: 85,
    );
    if (img == null) return null;
    final name = img.name.isEmpty ? 'quittung.jpg' : img.name;
    return (List<int>.from(await img.readAsBytes()), name);
  } catch (e) {
    if (context.mounted) showError(context, 'Datei konnte nicht geladen werden: $e');
    return null;
  }
}
