class Song {
  final String id;
  final String title;
  final String artist;
  final String? album;
  final String? albumId;
  final int? duration;
  final int? track;
  final String? coverArtId;
  final int? year;
  final String? genre;
  final String? path;

  const Song({
    required this.id,
    required this.title,
    required this.artist,
    this.album,
    this.albumId,
    this.duration,
    this.track,
    this.coverArtId,
    this.year,
    this.genre,
    this.path,
  });

  String get durationText {
    if (duration == null) return '--:--';
    final min = (duration! ~/ 60).toString().padLeft(2, '0');
    final sec = (duration! % 60).toString().padLeft(2, '0');
    return '$min:$sec';
  }

  factory Song.fromJson(Map<String, dynamic> json) {
    return Song(
      id: json['id'].toString(),
      title: json['title']?.toString() ?? 'Unknown',
      artist: json['artist']?.toString() ?? 'Unknown',
      album: json['album']?.toString(),
      albumId: json['albumId']?.toString(),
      duration: json['duration'] as int?,
      track: json['track'] as int?,
      coverArtId: json['coverArt']?.toString(),
      year: json['year'] as int?,
      genre: json['genre']?.toString(),
      path: json['path']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'album': album,
    'albumId': albumId,
    'duration': duration,
    'track': track,
    'coverArt': coverArtId,
    'year': year,
    'genre': genre,
    'path': path,
  };
}
