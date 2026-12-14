import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../data/db/database.dart';

/// Full-screen PDF viewer: continuous scroll and pinch zoom via pdfrx.
/// Restoring last page/zoom is Milestone 2.
class ViewerScreen extends ConsumerStatefulWidget {
  const ViewerScreen({super.key, required this.document});

  final Document document;

  @override
  ConsumerState<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends ConsumerState<ViewerScreen> {
  final _controller = PdfViewerController();
  int? _page;
  int? _pageCount;

  @override
  Widget build(BuildContext context) {
    final path =
        ref.read(fileStoreProvider).absolutePath(widget.document.relativePath);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.document.displayName),
        actions: [
          IconButton(
            tooltip: 'Share',
            icon: const Icon(Icons.ios_share),
            onPressed: () => SharePlus.instance.share(ShareParams(
              files: [XFile(path, mimeType: 'application/pdf')],
              fileNameOverrides: ['${widget.document.displayName}.pdf'],
            )),
          ),
        ],
        bottom: _page == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(20),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('Page $_page of ${_pageCount ?? '?'}'),
                ),
              ),
      ),
      body: PdfViewer.file(
        path,
        controller: _controller,
        params: PdfViewerParams(
          onViewerReady: (doc, _) =>
              setState(() => _pageCount = doc.pages.length),
          onPageChanged: (n) => setState(() => _page = n),
        ),
      ),
    );
  }
}
