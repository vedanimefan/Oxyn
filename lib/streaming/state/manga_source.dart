import 'package:oxyn/common/models/unified_chapter.dart';
import 'package:oxyn/streaming/models/chapter_page.dart';
import 'package:oxyn/streaming/state/media_source.dart';

abstract class MangaSource extends MediaSource {
  Future<List<UnifiedChapter>> getChapters(String mangaId, {bool forceRefresh = false});
  Future<List<ChapterPage>> getPages(String chapterId);
}
