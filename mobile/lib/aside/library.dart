import '../entities/pinepods_episode.dart';
import '../services/pinepods/pinepods_service.dart';

const defaultServer = 'https://attention-monger.tail81e675.ts.net';

bool isCleanShow(String? title) =>
    title?.trimRight().endsWith(' — Clean') ?? false;

Future<List<PinepodsEpisode>> cleanLibrary(
  PinepodsService api,
  int userId,
) async {
  final items = await api.getServerDownloads(userId);
  return items
      .where((item) => !item.isYoutube && isCleanShow(item.podcastName))
      .toList()
    ..sort((a, b) => b.episodePubDate.compareTo(a.episodePubDate));
}
