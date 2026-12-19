import 'package:material_ui/material_ui.dart';

import 'demo_map.dart';

void main() => runApp(const WayToWard());

class WayToWard extends StatelessWidget {
  const WayToWard({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WayToWard',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff00695c)),
        scaffoldBackgroundColor: const Color(0xfff3f7fa),
      ),
      home: const DemoMapScreen(),
    );
  }
}

