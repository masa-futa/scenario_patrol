import 'package:flutter/material.dart';

part 'sale_badge.dart';

/// A product in the cart list.
class ProductCard extends StatelessWidget {
  const ProductCard({super.key, required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => Card(child: Text(title));
}
