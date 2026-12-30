class Playlist {
  final String id;
  final String name;
  final String? comment;
  final String? owner;
  final int? songCount;
  final int? duration;
  final String? coverArtId;
  final bool? isPublic;

  const Playlist({
    required this.id,
    required this.name,
    this.comment,
    this.owner,
    this.songCount,
    this.duration,
    this.coverArtId,
    this.isPublic,
  });

  factory Playlist.fromJson(Map<String, dynamic> json) {
    return Playlist(
      id: json['id'].toString(),
      name: json['name']?.toString() ?? 'Untitled',
      comment: json['comment']?.toString(),
      owner: json['owner']?.toString(),
      songCount: json['songCount'] as int?,
      duration: json['duration'] as int?,
      coverArtId: json['coverArt']?.toString(),
      isPublic: json['public'],
    );
  }

  Playlist copyWith({String? name, bool? isPublic}) {
    return Playlist(
      id: id,
      name: name ?? this.name,
      comment: comment,
      owner: owner,
      songCount: songCount,
      duration: duration,
      coverArtId: coverArtId,
      isPublic: isPublic ?? this.isPublic,
    );
  }
}
