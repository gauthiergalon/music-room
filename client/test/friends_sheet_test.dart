import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/controllers/friends_controller.dart';
import 'package:mobile/models/friend.dart';
import 'package:mobile/widgets/friends_sheet.dart';
import 'package:provider/provider.dart';

/// Answers from memory instead of the API.
class _FakeFriends extends FriendsController {
  _FakeFriends(this._all);

  final List<Friend> _all;
  final List<String> calls = [];

  @override
  bool get isLoading => false;
  @override
  List<Friend> get friends => _all;
  @override
  List<Friend> get pendingRequests =>
      _all.where((f) => f.isPending && !f.isSender).toList();
  @override
  List<Friend> get sentRequests =>
      _all.where((f) => f.isPending && f.isSender).toList();
  @override
  List<Friend> get acceptedFriends => _all.where((f) => !f.isPending).toList();

  @override
  Future<void> fetchFriends() async {}
  @override
  Future<void> addFriend(String username) async => calls.add('add $username');
  @override
  Future<void> acceptRequest(String friendId) async =>
      calls.add('accept $friendId');
  @override
  Future<void> rejectRequest(String friendId) async =>
      calls.add('reject $friendId');
}

void main() {
  testWidgets('friends, requests and sent ones, with an inline add field', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    final friends = _FakeFriends(const [
      Friend(
        friendId: 'a',
        username: 'alice',
        isPending: false,
        isSender: false,
      ),
      Friend(friendId: 'b', username: 'bob', isPending: true, isSender: false),
      Friend(friendId: 'c', username: 'carol', isPending: true, isSender: true),
    ]);

    await tester.pumpWidget(
      ChangeNotifierProvider<FriendsController>.value(
        value: friends,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showFriendsSheet(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('1 friend · 1 waiting for you'), findsOneWidget);
    expect(find.text('Requests · 1'), findsOneWidget);
    expect(find.text('Your friends · 1'), findsOneWidget);
    expect(find.text('Sent · 1'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);

    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(friends.calls, ['accept b']);

    await tester.enterText(find.byType(TextField), '  dave ');
    await tester.tap(find.byTooltip('Send request'));
    await tester.pumpAndSettle();
    expect(friends.calls.last, 'add dave');
    expect(find.text('dave'), findsNothing); // the field is cleared
  });
}
