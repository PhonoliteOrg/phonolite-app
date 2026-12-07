import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:phonolite_app/application/controllers/playlists/playlist_editor_controller.dart';
import 'package:phonolite_app/data/models/app/action_scope.dart';
import 'package:phonolite_app/ui/controller_binding.dart';
import 'package:phonolite_app/ui/shared/design_system/controls/obsidian_text_field.dart';
import 'package:phonolite_app/ui/shared/design_system/icons/svg_asset_icon.dart';
import 'package:phonolite_app/ui/shared/design_system/interaction/obsidian_tap_target.dart';
import 'package:phonolite_app/ui/shared/design_system/modals/modal_action_button.dart';
import 'package:phonolite_app/ui/shared/design_system/modals/obsidian_editor_dialog.dart';
import 'package:phonolite_app/ui/shared/design_system/modals/obsidian_modal_scope.dart';
import 'package:phonolite_app/ui/shared/design_system/theme/obsidian_palette.dart';
import 'package:phonolite_app/ui/shared/music/artwork/album_art.dart';
import 'package:phonolite_app/ui/shared/music/local_server_toggle.dart';

export 'package:phonolite_app/application/controllers/playlists/playlist_editor_controller.dart'
    show PlaylistEditorSubmit, PlaylistEditorTarget;

class PlaylistEditorModal extends StatefulWidget {
  final String title;
  final String initialValue;
  final String initialDescription;
  final PlaylistEditorSubmit onSubmit;
  final String? initialImageUrl;
  final bool showTargetSelector;
  final PlaylistEditorTarget initialTarget;

  /// Optional explanation shown above the fields, recomputed when the target changes.
  final String Function(PlaylistEditorTarget target)? messageFor;

  const PlaylistEditorModal({
    super.key,
    required this.title,
    required this.initialValue,
    required this.onSubmit,
    this.initialDescription = '',
    this.initialImageUrl,
    this.showTargetSelector = false,
    this.initialTarget = PlaylistEditorTarget.local,
    this.messageFor,
  });

  @override
  State<PlaylistEditorModal> createState() => _PlaylistEditorModalState();
}

class _PlaylistEditorModalState extends State<PlaylistEditorModal> with ControllerBinding<PlaylistEditorModal> {
  static const int _maxNameLength = PlaylistEditorController.maxNameLength;
  static const int _maxDescriptionLength = PlaylistEditorController.maxDescriptionLength;

  late final PlaylistEditorController _feature = bindController(
    PlaylistEditorController(widget.onSubmit, widget.initialTarget),
  );
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;

  // The formatters count grapheme clusters and let IME composition finish before truncating, so
  // emoji are never split and CJK input is not interrupted.
  static final List<TextInputFormatter> _nameFormatters = [LengthLimitingTextInputFormatter(_maxNameLength)];
  static final List<TextInputFormatter> _descriptionFormatters = [
    LengthLimitingTextInputFormatter(_maxDescriptionLength),
  ];

  @override
  void initState() {
    super.initState();

    _nameController = TextEditingController(
      text: PlaylistEditorController.limitCharacters(widget.initialValue.trim(), _maxNameLength),
    );
    _descriptionController = TextEditingController(
      text: PlaylistEditorController.limitCharacters(widget.initialDescription.trim(), _maxDescriptionLength),
    );

    _nameController.addListener(_handleFieldChanged);
    _descriptionController.addListener(_handleFieldChanged);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();

    super.dispose();
  }

  void _handleFieldChanged() => setState(() {});

  Future<void> _submit() async {
    final saved = await _feature.submit(_nameController.text, _descriptionController.text);

    // A dismissed dialog stays mounted through its exit animation; popping then would close the route below.
    if (mounted && saved && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop();
    }
  }

  Widget _buildContent(BuildContext context, double contentWidth) {
    final theme = Theme.of(context);
    // Composing text can briefly exceed the limit until the IME commits, so the counter is clamped.
    final currentLength = _nameController.text.characters.length.clamp(0, _maxNameLength);
    final descriptionLength = _descriptionController.text.characters.length.clamp(0, _maxDescriptionLength);
    final extraTextHeight = (MediaQuery.textScalerOf(context).scale(16) - 16).clamp(0.0, double.infinity);
    final touchLayout = ObsidianModalScope.usesTouchTargets(context);
    final formHeight = (touchLayout ? 320 : 280) + extraTextHeight * (touchLayout ? 8 : 6);
    final nameFieldHeight = (touchLayout ? 56 : 48) + extraTextHeight;
    final compact = contentWidth < formHeight + 24 + 280 + extraTextHeight * 2;

    final imagePicker = Align(
      alignment: compact ? Alignment.center : Alignment.centerLeft,
      child: _PlaylistImagePicker(
        title: _nameController.text.trim().isEmpty ? 'Playlist' : _nameController.text.trim(),
        imageUrl: widget.initialImageUrl,
        bytes: _feature.selectedImageBytes,
        size: compact ? 180 : formHeight,
        onTap: () => unawaited(_feature.pickImage()),
      ),
    );

    final fields = SizedBox(
      height: formHeight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showTargetSelector) ...[
            Align(
              alignment: touchLayout ? Alignment.center : Alignment.centerLeft,
              child: LocalServerToggle(
                value: _feature.target == PlaylistEditorTarget.local ? ActionScope.local : ActionScope.server,
                onChanged: (value) => _feature.setTarget(
                  value == ActionScope.local ? PlaylistEditorTarget.local : PlaylistEditorTarget.server,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          _PlaylistFieldHeading(label: 'Name', counter: '$currentLength/$_maxNameLength'),
          const SizedBox(height: 6),
          ObsidianTextField.editor(
            controller: _nameController,
            hintText: 'Playlist name',
            height: nameFieldHeight,
            inputFormatters: _nameFormatters,
            onSubmitted: (_) => FocusScope.of(context).unfocus(),
          ),
          const SizedBox(height: 16),
          _PlaylistFieldHeading(label: 'Description', counter: '$descriptionLength/$_maxDescriptionLength'),
          const SizedBox(height: 6),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => ObsidianTextField.editor(
                controller: _descriptionController,
                hintText: 'Playlist description',
                height: constraints.maxHeight,
                minLines: 1,
                maxLines: null,
                inputFormatters: _descriptionFormatters,
                keyboardType: TextInputType.multiline,
                onSubmitted: (_) => FocusScope.of(context).unfocus(),
              ),
            ),
          ),
        ],
      ),
    );

    final imageError = _feature.imageError == null
        ? null
        : Text(_feature.imageError!, style: theme.textTheme.labelSmall?.copyWith(color: Colors.redAccent));

    final editor = compact
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [imagePicker, const SizedBox(height: 18), fields],
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              imagePicker,
              const SizedBox(width: 24),
              Expanded(child: fields),
            ],
          );

    final message = widget.messageFor?.call(_feature.target);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (message != null) ...[
          Text(message, style: theme.textTheme.bodyMedium?.copyWith(color: ObsidianPalette.textMuted, height: 1.4)),
          const SizedBox(height: 16),
        ],
        editor,
        if (imageError != null) ...[const SizedBox(height: 10), imageError],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ObsidianEditorDialog(
    title: widget.title,
    saving: _feature.saving,
    contentBuilder: _buildContent,
    actions: [
      ModalActionButton.save(
        saving: _feature.saving,
        onPressed: _nameController.text.trim().isNotEmpty ? _submit : null,
      ),
    ],
  );
}

class _PlaylistImagePicker extends StatelessWidget {
  final String title;
  final String? imageUrl;
  final Uint8List? bytes;
  final double size;
  final VoidCallback onTap;

  const _PlaylistImagePicker({
    required this.title,
    required this.imageUrl,
    required this.bytes,
    required this.size,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final imageBytes = bytes;
    final imagePath = imageUrl?.trim();
    final hasImage = imageBytes != null || (imagePath != null && imagePath.isNotEmpty);
    final quietPlaceholder = _QuietPlaylistArtPlaceholder(size: size);
    final Widget art;

    if (imageBytes == null && hasImage) {
      art = AlbumArt(title: title, size: size, imageUrl: imagePath, placeholder: quietPlaceholder);
    } else if (imageBytes == null) {
      art = quietPlaceholder;
    } else {
      art = Image.memory(
        imageBytes,
        width: size,
        height: size,
        // Decode at the displayed size instead of the picked file's full resolution.
        cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => quietPlaceholder,
      );
    }

    return SizedBox(
      width: size,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: 'Choose image',
            preferBelow: true,
            verticalOffset: 10,
            child: ObsidianTapTarget(
              onTap: onTap,
              focusRingRadius: BorderRadius.zero,
              child: ClipRect(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(width: size, height: size, child: art),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          border: Border.all(color: ObsidianPalette.border),
                        ),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconTheme.merge(
                          data: const IconThemeData(color: ObsidianPalette.textMuted),
                          child: const SvgAssetIcon(assetName: 'assets/icons/phonolite/image-plus.svg', size: 34),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Choose image',
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(color: ObsidianPalette.textMuted, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuietPlaylistArtPlaceholder extends StatelessWidget {
  final double size;

  const _QuietPlaylistArtPlaceholder({required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(width: size, height: size, color: ObsidianPalette.obsidianGlass.withValues(alpha: 0.5));
  }
}

class _PlaylistFieldHeading extends StatelessWidget {
  final String label;
  final String counter;

  const _PlaylistFieldHeading({required this.label, required this.counter});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(color: ObsidianPalette.textMuted, letterSpacing: 1.2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          counter,
          style: theme.textTheme.labelSmall?.copyWith(color: ObsidianPalette.textMuted, letterSpacing: 0.6),
        ),
      ],
    );
  }
}
