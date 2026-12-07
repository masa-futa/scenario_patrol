import 'package:flutter/material.dart';

abstract class BaseCard extends StatelessWidget {
  const BaseCard({super.key});
}

class ItemList<T> extends StatelessWidget {
  const ItemList({super.key});

  @override
  Widget build(BuildContext context) => const Placeholder();
}

class PriceTag extends StatelessWidget {
  const PriceTag({super.key});

  @override
  Widget build(BuildContext context) => const Placeholder();
}
