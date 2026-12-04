import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ui.dart';

enum LegalDocument {
  privacy('Privacy Policy'),
  terms('Terms of Service');

  const LegalDocument(this.title);
  final String title;
}

class LegalDocumentPage extends StatelessWidget {
  const LegalDocumentPage({super.key, required this.document});

  final LegalDocument document;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    appBar: AppBar(
      titleSpacing: 16,
      title: Text(
        context.tr(document.title),
        style: const TextStyle(fontSize: 20),
      ),
    ),
    body: AndroidView(
      viewType: 'daily_attendance/legal_document',
      creationParams: {'document': document.name},
      creationParamsCodec: const StandardMessageCodec(),
    ),
  );
}
