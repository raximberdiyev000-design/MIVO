
import 'package:flutter/material.dart';
import 'chat_screen.dart';
import 'contacts_screen.dart';

void main() {
  runApp(const MivoApp());
}

class MivoApp extends StatelessWidget {
  const MivoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'MIVO',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF101820),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF36C5FC),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const MivoHome(),
    );
  }
}

class MivoHome extends StatefulWidget {
  const MivoHome({super.key});

  @override
  State<MivoHome> createState() => _MivoHomeState();
}

class _MivoHomeState extends State<MivoHome> {
  int selectedIndex = 0;

  final List<Widget> pages = const [
    ChatScreen(),
    ContactsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: selectedIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) {
          setState(() {
            selectedIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble),
            label: 'Xabarlar',
          ),
          NavigationDestination(
            icon: Icon(Icons.contacts_outlined),
            selectedIcon: Icon(Icons.contacts),
            label: 'Kontaktlar',
          ),
        ],
      ),
    );
  }
}
