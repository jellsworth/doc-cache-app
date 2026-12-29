import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/providers.dart';
import '../../ingestion/pdf_downloader.dart';
import 'add_pdf.dart';

/// Takes a link and downloads the PDF behind it. Pops with the PickedPdf, or
/// null if cancelled. Errors are shown in place so the link can be corrected.
class LinkDialog extends ConsumerStatefulWidget {
  const LinkDialog({super.key});

  @override
  ConsumerState<LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends ConsumerState<LinkDialog> {
  final _url = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim();
    if (!mounted || text == null || text.isEmpty) return;
    setState(() {
      _url.text = text;
      _error = null;
    });
  }

  Future<void> _download() async {
    final uri = PdfDownloader.parseUrl(_url.text);
    if (uri == null) {
      setState(() => _error = "That doesn't look like a web link.");
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final pdf = await ref
          .read(pdfDownloaderProvider)
          .download(uri, tempDir: await getTemporaryDirectory());
      if (mounted) {
        Navigator.pop(context, pdf);
      } else {
        // Cancelled while downloading: nobody is left to use the file.
        await discardPdfs([pdf]);
      }
    } on PdfDownloadException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = "Couldn't download that file.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Add from a link'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _url,
              autofocus: true,
              enabled: !_busy,
              keyboardType: TextInputType.url,
              autocorrect: false,
              onSubmitted: (_) => _download(),
              decoration: InputDecoration(
                labelText: 'Link to a PDF',
                errorText: _error,
                errorMaxLines: 4,
                suffixIcon: IconButton(
                  tooltip: 'Paste',
                  icon: const Icon(Icons.content_paste),
                  onPressed: _busy ? null : _paste,
                ),
              ),
            ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: LinearProgressIndicator(),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _busy ? null : _download,
            child: Text(_busy ? 'Downloading…' : 'Download'),
          ),
        ],
      );
}
