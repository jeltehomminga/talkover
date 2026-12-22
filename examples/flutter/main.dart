// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
// Small screens to walk with VoiceOver. The launch argument --route picks one of them:
//   xcrun simctl launch booted com.example.basket --route=/basket  (or /lost-label, /problems, /orders, /same-words)
import 'package:material_ui/material_ui.dart';

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: switch (WidgetsBinding.instance.platformDispatcher.defaultRouteName) {
            '/lost-label' => const Basket(lostLabel: true),
            '/problems' => const Problems(),
            '/orders' => const Orders(),
            '/same-words' => const SameWords(),
            _ => const Basket(),
          },
        ),
      ),
    );
  }
}

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key, this.level = 1});

  final String text;
  final int? level;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      headingLevel: level, // iOS gets a heading only from the level
      child: Text(text, style: Theme.of(context).textTheme.headlineMedium),
    );
  }
}

class Basket extends StatefulWidget {
  const Basket({super.key, this.lostLabel = false});

  /// Whether the first remove button misses its tooltip.
  final bool lostLabel;

  @override
  State<Basket> createState() => _BasketState();
}

class _BasketState extends State<Basket> {
  bool giftWrap = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          const Heading('Basket'),
          for (final name in ['Milk', 'Bread'])
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(name),
                IconButton(
                  tooltip: widget.lostLabel && name == 'Milk' ? null : 'Remove ${name.toLowerCase()}',
                  icon: const Icon(Icons.delete),
                  onPressed: () {},
                ),
              ],
            ),
          const TextField(decoration: InputDecoration(labelText: 'Voucher code', border: OutlineInputBorder())),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Gift wrap'),
            value: giftWrap,
            onChanged: (value) => setState(() => giftWrap = value),
          ),
          FilledButton(onPressed: () {}, child: const Text('Pay 4.20 euros')),
        ],
      ),
    );
  }
}

// The same basket, with mistakes in it.
class Problems extends StatelessWidget {
  const Problems({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          // A heading without a level.
          const Heading('Basket', level: null),
          // An image without a semanticLabel: VoiceOver has nothing to stop at.
          Image.asset('assets/icon.png', width: 96, height: 96),
          // An icon button without a tooltip.
          IconButton(icon: const Icon(Icons.delete), onPressed: () {}),
          // A button without a role.
          GestureDetector(
            onTap: () {},
            child: Container(padding: const EdgeInsets.all(12), color: Colors.teal.shade50, child: const Text('Add to basket')),
          ),
          // A code name as the label.
          Semantics(
            label: 'btn_pay',
            button: true,
            excludeSemantics: true,
            onTap: () {},
            child: FilledButton(onPressed: () {}, child: const Text('Pay 4.20 euros')),
          ),
          // A label and a hint that are long together.
          Semantics(
            label: 'Delivery, tomorrow between eight and twelve',
            hint: 'Opens the other times',
            button: true,
            excludeSemantics: true,
            onTap: () {},
            child: FilledButton.tonal(onPressed: () {}, child: const Text('Delivery: tomorrow, 8 to 12')),
          ),
        ],
      ),
    );
  }
}

// A list that scrolls. ListView.builder makes a row only when it is near the screen.
class Orders extends StatelessWidget {
  const Orders({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      itemCount: 31,
      itemBuilder: (context, index) => index == 0
          ? const Padding(padding: EdgeInsets.all(16), child: Heading('Orders'))
          : ListTile(title: Text('Order ${1025 - index}'), onTap: () {}),
    );
  }
}

// Neighbours with the same words, and more after them.
class SameWords extends StatelessWidget {
  const SameWords({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          const Heading('Addresses'),
          for (var i = 0; i < 3; i++) OutlinedButton(onPressed: () {}, child: const Text('Edit')),
          const Text('Three addresses'),
          FilledButton(onPressed: () {}, child: const Text('Add address')),
        ],
      ),
    );
  }
}
