class Album {
  final String id;
  final String name;
  final String? artist;
  final String? artistId;
  final String? coverArtId;
  final int? songCount;
  final int? duration;
  final int? year;
  final String? genre;

  const Album({
    required this.id,
    required this.name,
    this.artist,
    this.artistId,
    this.coverArtId,
    this.songCount,
    this.duration,
    this.year,
    this.genre,
  });

  factory Album.fromJson(Map<String, dynamic> json) {
    return Album(
      id: json['id'].toString(),
      name: json['name']?.toString() ?? 'Unknown Album',
      artist: json['artist']?.toString(),
      artistId: json['artistId']?.toString(),
      coverArtId: json['coverArt']?.toString(),
      songCount: json['songCount'] as int?,
      duration: json['duration'] as int?,
      year: json['year'] as int?,
      genre: json['genre']?.toString(),
    );
  }
}
