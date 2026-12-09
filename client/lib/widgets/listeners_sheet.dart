import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/auth_controller.dart';
import '../controllers/friends_controller.dart';
import '../controllers/room_controller.dart';
import '../core/utils/ui_utils.dart';
import '../models/room.dart';
import '../models/room_user.dart';
import '../models/user.dart';
import 'option_sheet.dart';
import 'user_profile_dialog.dart';

/// The room's people and, for its owner, its settings: visibility, license,
/// invitations and who controls the playback. Slides in from the right.
void showListenersSheet(BuildContext context) {
  final room = context.read<RoomController>().currentRoom;
  if (room == null) return;
  showSideSheet(
    context,
    title: room.name,
    builder: (_) => const _ListenersSheet(),
  );
}

class _ListenersSheet extends StatelessWidget {
  const _ListenersSheet();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RoomController>();
    final user = context.watch<AuthController>().user;
    final room = controller.currentRoom;
    if (room == null || user == null) return const SizedBox.shrink();

    final isOwner = user.id == room.owner;
    final listeners = room.listeners;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        if (isOwner) ...[
          const SheetSectionTitle('Room settings'),
          _VisibilityCard(room: room, user: user),
          _LicenseCard(room: room),
          const SizedBox(height: 4),
          FilledButton.tonalIcon(
            onPressed: () => _showInviteSheet(context, listeners, user),
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('Invite a friend'),
          ),
          const SizedBox(height: 8),
        ],
        SheetSectionTitle(
          listeners.length == 1
              ? 'Listening now · 1'
              : 'Listening now · ${listeners.length}',
        ),
        for (final listener in listeners)
          _ListenerCard(
            listener: listener,
            room: room,
            isMe: listener.id == user.id,
            canDelegate: isOwner && listener.id != room.owner,
          ),
      ],
    );
  }
}

/// A setting that is on or off, as a tonal card with a switch.
class _SwitchCard extends StatelessWidget {
  const _SwitchCard({
    required this.icon,
    required this.label,
    required this.description,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final String description;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    return OptionCard(
      icon: icon,
      label: label,
      description: description,
      selected: value,
      onTap: onChanged == null ? null : () => onChanged(!value),
      trailing: Switch(value: value, onChanged: onChanged),
    );
  }
}

class _VisibilityCard extends StatelessWidget {
  const _VisibilityCard({required this.room, required this.user});

  final Room room;
  final User user;

  @override
  Widget build(BuildContext context) {
    // Making a room private is a premium feature; going public never is.
    final locked = room.isPublic && !user.isSubscribed;

    return _SwitchCard(
      icon: room.isPublic ? Icons.lock_open_outlined : Icons.lock_outline,
      label: 'Private room',
      description: locked
          ? 'Requires the paid subscription'
          : room.isPublic
          ? 'Anyone can find and join it'
          : 'Only invited friends can join',
      value: !room.isPublic,
      onChanged: locked
          ? null
          : (_) => _run(
              context,
              context.read<RoomController>().togglePrivacy,
              'Could not change the room visibility',
            ),
    );
  }
}

class _LicenseCard extends StatelessWidget {
  const _LicenseCard({required this.room});

  final Room room;

  @override
  Widget build(BuildContext context) {
    return _SwitchCard(
      icon: room.isLicensed ? Icons.verified_user_outlined : Icons.queue_music,
      label: 'Invited users only',
      description: room.isLicensed
          ? 'Only you and invited friends can edit the queue'
          : 'Every listener can edit the queue',
      value: room.isLicensed,
      onChanged: (_) => _run(
        context,
        context.read<RoomController>().toggleLicense,
        'Could not change who can edit the queue',
      ),
    );
  }
}

class _ListenerCard extends StatelessWidget {
  const _ListenerCard({
    required this.listener,
    required this.room,
    required this.isMe,
    required this.canDelegate,
  });

  final RoomUser listener;
  final Room room;
  final bool isMe;
  final bool canDelegate;

  bool get _isOwner => listener.id == room.owner;

  bool get _controlsPlayback =>
      room.delegateUserId == listener.id &&
      room.delegateConnectionId == listener.connectionId;

  void _openProfile(BuildContext context) => showUserProfileDialog(
    context,
    listener.id,
    initialUsername: listener.username,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: isMe ? null : () => _openProfile(context),
          leading: UserAvatar(name: listener.username, highlighted: _isOwner),
          title: Text(
            isMe ? '${listener.username} (you)' : listener.username,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(listener.deviceName),
                if (_isOwner)
                  _Badge(
                    icon: Icons.emoji_events_outlined,
                    label: 'Owner',
                    background: colors.tertiaryContainer,
                    foreground: colors.onTertiaryContainer,
                  ),
                if (_controlsPlayback)
                  _Badge(
                    icon: Icons.play_circle_outline,
                    label: 'Controls playback',
                    background: colors.primaryContainer,
                    foreground: colors.onPrimaryContainer,
                  ),
              ],
            ),
          ),
          trailing: canDelegate ? _menu(context) : null,
        ),
      ),
    );
  }

  Widget _menu(BuildContext context) {
    final controller = context.read<RoomController>();

    return PopupMenuButton<VoidCallback>(
      tooltip: 'Options',
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: () => _run(
            context,
            () => _controlsPlayback
                ? controller.revokeDelegate()
                : controller.delegateDevice(listener),
            'Could not change who controls the playback',
          ),
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              _controlsPlayback
                  ? Icons.stop_circle_outlined
                  : Icons.play_circle_outline,
            ),
            title: Text(
              _controlsPlayback ? 'Take back control' : 'Give playback control',
            ),
          ),
        ),
        PopupMenuItem(
          value: () => _openProfile(context),
          child: const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.person_outline),
            title: Text('View profile'),
          ),
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: foreground),
            const SizedBox(width: 4),
            Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: foreground),
            ),
          ],
        ),
      ),
    );
  }
}

/// Friends who are not in the room yet, each with an invite button.
Future<void> _showInviteSheet(
  BuildContext context,
  List<RoomUser> listeners,
  User user,
) async {
  final friendsController = context.read<FriendsController>();
  final roomController = context.read<RoomController>();

  try {
    await friendsController.fetchFriends();
  } catch (e) {
    if (context.mounted) UiUtils.showError(context, e.toString());
    return;
  }
  if (!context.mounted) return;

  final listenerIds = listeners.map((listener) => listener.id).toSet();
  final friends = friendsController.acceptedFriends
      .where(
        (friend) =>
            friend.friendId != user.id &&
            !listenerIds.contains(friend.friendId),
      )
      .toList();

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => SheetBody(
      title: 'Invite a friend',
      subtitle: friends.isEmpty
          ? 'All your friends are already here, or you have none yet.'
          : 'They can join even if the room is private.',
      children: [
        for (final friend in friends)
          OptionCard(
            icon: Icons.person_outline,
            label: friend.username ?? 'Unknown user',
            onTap: () => showUserProfileDialog(
              context,
              friend.friendId,
              initialUsername: friend.username,
            ),
            trailing: FilledButton.tonal(
              onPressed: () async {
                Navigator.of(sheetContext).pop();
                try {
                  await roomController.inviteToRoom(friend.friendId);
                  if (context.mounted) {
                    UiUtils.showSuccess(
                      context,
                      'Invitation sent to ${friend.username ?? 'your friend'}',
                    );
                  }
                } catch (e) {
                  if (context.mounted) UiUtils.showError(context, e.toString());
                }
              },
              child: const Text('Invite'),
            ),
          ),
      ],
    ),
  );
}

Future<void> _run(
  BuildContext context,
  Future<void> Function() action,
  String failure,
) async {
  try {
    await action();
  } catch (_) {
    if (context.mounted) UiUtils.showError(context, failure);
  }
}
