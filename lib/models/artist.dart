class Artist {
  final String id;
  final String name;
  final String? coverArtId;
  final int? albumCount;

  const Artist({
    required this.id,
    required this.name,
    this.coverArtId,
    this.albumCount,
  });

  factory Artist.fromJson(Map<String, dynamic> json) {
    return Artist(
      id: json['id'].toString(),
      name: json['name']?.toString() ?? 'Unknown Artist',
      coverArtId: json['coverArt']?.toString(),
      albumCount: json['albumCount'] as int?,
    );
  }
}
