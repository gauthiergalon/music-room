import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/friends_controller.dart';
import '../core/utils/ui_utils.dart';
import '../models/friend.dart';
import 'option_sheet.dart';
import 'user_profile_dialog.dart';

/// Friends, requests received and sent, and adding someone, in a sheet that
/// rises from the bottom and can be dragged taller.
Future<void> showFriendsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (_, scrollController) =>
          _FriendsSheet(scrollController: scrollController),
    ),
  );
}

class _FriendsSheet extends StatefulWidget {
  const _FriendsSheet({required this.scrollController});

  final ScrollController scrollController;

  @override
  State<_FriendsSheet> createState() => _FriendsSheetState();
}

class _FriendsSheetState extends State<_FriendsSheet> {
  final _usernameController = TextEditingController();
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      await context.read<FriendsController>().fetchFriends();
    } catch (e) {
      if (mounted) UiUtils.showError(context, e.toString());
    }
  }

  Future<void> _sendRequest() async {
    final username = _usernameController.text.trim();
    if (username.isEmpty || _isSending) return;

    setState(() => _isSending = true);
    final sent = await _run(
      (friends) => friends.addFriend(username),
      'Request sent to $username',
    );
    if (!mounted) return;
    setState(() => _isSending = false);
    if (sent) {
      _usernameController.clear();
      FocusScope.of(context).unfocus();
    }
  }

  Future<bool> _run(
    Future<void> Function(FriendsController friends) action,
    String success,
  ) async {
    try {
      await action(context.read<FriendsController>());
      if (mounted) UiUtils.showSuccess(context, success);
      return true;
    } catch (e) {
      if (mounted) UiUtils.showError(context, e.toString());
      return false;
    }
  }

  void _openProfile(Friend friend) => showUserProfileDialog(
    context,
    friend.friendId,
    initialUsername: friend.username,
  );

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<FriendsController>();
    final requests = controller.pendingRequests;
    final sent = controller.sentRequests;
    final friends = controller.acceptedFriends;
    final firstLoad = controller.isLoading && controller.friends.isEmpty;

    return Padding(
      // The field stays above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListView(
        controller: widget.scrollController,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          SheetHeader(
            title: 'Friends',
            subtitle: _summary(friends.length, requests.length),
          ),
          _AddFriendField(
            controller: _usernameController,
            isSending: _isSending,
            onSend: _sendRequest,
          ),
          const SizedBox(height: 16),
          if (firstLoad)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            if (requests.isNotEmpty) ...[
              SheetSectionTitle('Requests · ${requests.length}'),
              for (final friend in requests)
                _RequestCard(
                  friend: friend,
                  onOpen: () => _openProfile(friend),
                  onAccept: () => _run(
                    (friends) => friends.acceptRequest(friend.friendId),
                    'You are now friends with ${friend.username ?? 'them'}',
                  ),
                  onDecline: () => _run(
                    (friends) => friends.rejectRequest(friend.friendId),
                    'Request declined',
                  ),
                ),
              const SizedBox(height: 8),
            ],
            if (friends.isNotEmpty) ...[
              SheetSectionTitle('Your friends · ${friends.length}'),
              for (final friend in friends)
                _FriendCard(
                  friend: friend,
                  onOpen: () => _openProfile(friend),
                  onRemove: () => _run(
                    (friends) => friends.removeFriend(friend.friendId),
                    'Friend removed',
                  ),
                ),
              const SizedBox(height: 8),
            ],
            if (sent.isNotEmpty) ...[
              SheetSectionTitle('Sent · ${sent.length}'),
              for (final friend in sent)
                _SentCard(friend: friend, onOpen: () => _openProfile(friend)),
            ],
            if (requests.isEmpty && friends.isEmpty && sent.isEmpty)
              const _EmptyState(),
          ],
        ],
      ),
    );
  }

  static String _summary(int friends, int requests) {
    final count = friends == 1 ? '1 friend' : '$friends friends';
    if (requests == 0) return count;
    return '$count · $requests waiting for you';
  }
}

/// Add someone by username, right at the top of the sheet.
class _AddFriendField extends StatelessWidget {
  const _AddFriendField({
    required this.controller,
    required this.isSending,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool isSending;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: !isSending,
      textInputAction: TextInputAction.send,
      onSubmitted: (_) => onSend(),
      decoration: sheetFieldDecoration(
        context,
        label: 'Add a friend',
        hint: 'Their username',
        icon: Icons.person_search_outlined,
        suffix: Padding(
          padding: const EdgeInsets.only(right: 6),
          child: isSending
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : IconButton.filled(
                  tooltip: 'Send request',
                  onPressed: onSend,
                  icon: const Icon(Icons.send_rounded, size: 20),
                ),
        ),
      ),
    );
  }
}

/// A rounded tonal card with a user's avatar, as used across the sheet.
class _PersonCard extends StatelessWidget {
  const _PersonCard({
    required this.friend,
    required this.onOpen,
    this.subtitle,
    this.trailing,
    this.color,
    this.bottom,
  });

  final Friend friend;
  final VoidCallback onOpen;
  final String? subtitle;
  final Widget? trailing;
  final Color? color;

  /// Shown under the name row (the buttons of a request).
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final name = friend.username ?? 'Unknown user';
    final subtitle = this.subtitle;
    final trailing = this.trailing;
    final bottom = this.bottom;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: color ?? colors.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    UserAvatar(name: name),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium,
                          ),
                          if (subtitle != null)
                            Text(
                              subtitle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    ?trailing,
                  ],
                ),
                if (bottom != null) ...[const SizedBox(height: 10), bottom],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.friend,
    required this.onOpen,
    required this.onAccept,
    required this.onDecline,
  });

  final Friend friend;
  final VoidCallback onOpen;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    return _PersonCard(
      friend: friend,
      onOpen: onOpen,
      // Requests stand out: they wait for an answer.
      color: Theme.of(context).colorScheme.secondaryContainer,
      subtitle: 'Wants to be your friend',
      bottom: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: onDecline,
              child: const Text('Decline'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              onPressed: onAccept,
              child: const Text('Accept'),
            ),
          ),
        ],
      ),
    );
  }
}

class _FriendCard extends StatelessWidget {
  const _FriendCard({
    required this.friend,
    required this.onOpen,
    required this.onRemove,
  });

  final Friend friend;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return _PersonCard(
      friend: friend,
      onOpen: onOpen,
      subtitle: 'Friend',
      trailing: PopupMenuButton<VoidCallback>(
        tooltip: 'Options',
        onSelected: (action) => action(),
        itemBuilder: (menuContext) {
          final error = Theme.of(menuContext).colorScheme.error;
          return [
            PopupMenuItem(
              value: onOpen,
              child: const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.person_outline),
                title: Text('View profile'),
              ),
            ),
            PopupMenuItem(
              value: onRemove,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                iconColor: error,
                textColor: error,
                leading: const Icon(Icons.person_remove_outlined),
                title: const Text('Remove friend'),
              ),
            ),
          ];
        },
      ),
    );
  }
}

class _SentCard extends StatelessWidget {
  const _SentCard({required this.friend, required this.onOpen});

  final Friend friend;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return _PersonCard(
      friend: friend,
      onOpen: onOpen,
      subtitle: 'Waiting for an answer',
      trailing: Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Chip(
          avatar: Icon(
            Icons.schedule,
            size: 16,
            color: colors.onSurfaceVariant,
          ),
          label: const Text('Pending'),
          visualDensity: VisualDensity.compact,
          side: BorderSide.none,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          CircleAvatar(
            radius: 36,
            backgroundColor: colors.secondaryContainer,
            foregroundColor: colors.onSecondaryContainer,
            child: const Icon(Icons.group_outlined, size: 36),
          ),
          const SizedBox(height: 16),
          Text('No friends yet', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Type a username above to send a request.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
