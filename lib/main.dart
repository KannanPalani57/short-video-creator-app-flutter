import 'package:flutter/material.dart';
import 'package:reel_generator_app/short_creator_generator.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Short Video Creator',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: ShortCreatorScreen(),
    );
  }
}
