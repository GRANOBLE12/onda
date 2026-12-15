import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import 'package:youtube_explode_dart/solvers.dart';
import 'package:logging/logging.dart';

Future<void> main() async {
  Logger.root.level = Level.SEVERE;
  Logger.root.onRecord.listen((r) => print('LOG ${r.message.split("\n").first}'));
  final solver = await DenoEJSSolver.init();
  final yt = YoutubeExplode(jsSolver: solver);
  final results = await yt.search.search('la bilirubina juan luis guerra');
  final v = results.first;
  print('Video: ${v.id} ${v.title} ${v.duration}');
  final clients = {
    'default': null,
    'androidSdkless': [YoutubeApiClient.androidSdkless],
    'androidVr': [YoutubeApiClient.androidVr],
    'android': [YoutubeApiClient.android],
    'tv': [YoutubeApiClient.tv],
    'safari': [YoutubeApiClient.safari],
    'mweb': [YoutubeApiClient.mweb],
    'androidMusic': [YoutubeApiClient.androidMusic],
    'tvSimplyEmbedded': [YoutubeApiClient.tvSimplyEmbedded],
    'mediaConnect': [YoutubeApiClient.mediaConnect],
  };
  for (final e in clients.entries) {
    try {
      final m = await yt.videos.streams.getManifest(v.id, ytClients: e.value);
      final audio = m.audioOnly.where((s) => s.container == StreamContainer.mp4).withHighestBitrate();
      var bytes = 0;
      await for (final c in yt.videos.streams.get(audio)) {
        bytes += c.length;
        if (bytes > 300000) break;
      }
      print('OK   ${e.key}: ${m.audioOnly.length} audios, bajó ${bytes} bytes de ${audio.size.totalBytes}');
    } catch (err) {
      print('FAIL ${e.key}: ${err.toString().split('\n').first}');
    }
  }
  final ch = await yt.search.searchContent('karol g', filter: TypeFilters.channel);
  for (final c in ch.whereType<SearchChannel>().take(5)) {
    print('Canal: ${c.name} ${c.id} videos=${c.videoCount}');
  }
  yt.close();
}
