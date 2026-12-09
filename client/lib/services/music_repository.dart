import '../core/network/api_client.dart';
import '../models/track.dart';

class MusicRepository {
  const MusicRepository();

  Future<List<Track>> searchTracks(String query) async {
    final response = await ApiClient.get(
      '/music/search/${Uri.encodeComponent(query)}',
    );
    final items = response is Map ? response['items'] : null;
    if (items is! List) return [];
    return items
        .map((json) => Track.fromJson(Map<String, dynamic>.from(json as Map)))
        .toList();
  }
}
