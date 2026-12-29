import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../ingestion/pdf_importer.dart';
import '../items/item_screen.dart';
import 'import_review_screen.dart';
import 'link_dialog.dart';

enum _Source { file, link }

/// Asks where the PDF is coming from and fetches it. Returns an empty list if
/// the user backs out. The caller owns the temporary files and must pass them
/// to [discardPdfs] when done.
Future<List<PickedPdf>> choosePdfs(BuildContext context, WidgetRef ref) async {
  final source = await showModalBottomSheet<_Source>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.upload_file),
            title: const Text('Choose a file'),
            onTap: () => Navigator.pop(ctx, _Source.file),
          ),
          ListTile(
            leading: const Icon(Icons.link),
            title: const Text('Paste a link'),
            onTap: () => Navigator.pop(ctx, _Source.link),
          ),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return const [];
  switch (source) {
    case _Source.file:
      return ref.read(pdfImporterProvider).pick();
    case _Source.link:
      final pdf = await showDialog<PickedPdf>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const LinkDialog(),
      );
      return [?pdf];
  }
}

/// The PDF-first flow: get the PDF, read it, then show what was found for the
/// user to check. [categoryId] is set when starting from inside a category.
Future<void> addPdfToLibrary(BuildContext context, WidgetRef ref,
    {String? categoryId}) async {
  final picked = await choosePdfs(context, ref);
  if (picked.isEmpty) return;
  try {
    String? itemId;
    for (final (i, pdf) in picked.indexed) {
      if (!context.mounted) return;
      itemId = await Navigator.of(context).push<String>(MaterialPageRoute(
        builder: (_) => ImportReviewScreen(
          pdf: pdf,
          categoryId: categoryId,
          position: picked.length > 1 ? '${i + 1} of ${picked.length}' : null,
        ),
      ));
    }
    // After a single import, show where it went.
    if (picked.length == 1 && itemId != null && context.mounted) {
      final id = itemId;
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => ItemScreen(itemId: id)));
    }
  } finally {
    await discardPdfs(picked);
  }
}

/// Deletes the temporary copies once they are filed or abandoned.
Future<void> discardPdfs(List<PickedPdf> pdfs) async {
  for (final pdf in pdfs) {
    try {
      await File(pdf.path).delete();
    } on FileSystemException {
      // Already gone; the OS clears its temp folder too.
    }
  }
}
