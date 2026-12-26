import 'package:material_ui/material_ui.dart';

import '../library/song.dart';
import 'theme.dart';
import 'tokens.dart';

/// A title over an artist, in the glyphs of the song's language.
class SongText extends StatelessWidget {
  const SongText(
    this.song, {
    super.key,
    this.titleStyle,
    this.artistStyle,
    this.showArtist = true,
  });

  final Song song;
  final TextStyle? titleStyle;
  final TextStyle? artistStyle;
  final bool showArtist;

  @override
  Widget build(BuildContext context) {
    final locale = songLocale(song);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          song.title,
          locale: locale,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.bodyLarge!.merge(titleStyle),
        ),
        if (showArtist && song.artist.isNotEmpty)
          Text(
            song.artist,
            locale: locale,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodyMedium!
                .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)
                .merge(artistStyle),
          ),
      ],
    );
  }
}
