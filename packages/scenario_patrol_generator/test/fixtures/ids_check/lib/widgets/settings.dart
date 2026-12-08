import 'package:flutter/material.dart';

import '../test_ids.g.dart';

abstract final class Ids {
  static const darkMode = 'dark_mode';
}

class Item {
  const Item(this.name);
  final String name;
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  static const items = [Item('apple'), Item('banana')];

  @override
  Widget build(BuildContext context) {
    const suffix = 'first';
    return Column(
      children: [
        Switch(key: TestIds.switchId, value: true, onChanged: (_) {}),
        Switch(
          key: const ValueKey(Ids.darkMode),
          value: false,
          onChanged: (_) {},
        ),
        for (final item in items)
          Text(item.name, key: Key('item_${item.name}')),
        Text('first', key: ValueKey('row_' + suffix)),
        // None of these can be a string, so none can be an identifier.
        ListView.builder(
          itemCount: 3,
          itemBuilder: (context, index) => Text('$index', key: ValueKey(index)),
        ),
        const SizedBox(key: ValueKey<int>(3)),
        for (final Item item in items) SizedBox(key: ValueKey(item)),
        SizedBox(key: ValueKey(Item('x'))),
        const SizedBox(key: ValueKey(42)),
      ],
    );
  }
}
