
import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';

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
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF10131C),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF6C63FF),
        ),
      ),
      home: const ContactsScreen(),
    );
  }
}

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key});

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  List<Contact> contacts = [];
  bool loading = false;
  String search = '';

  Future<void> loadContacts() async {
    setState(() => loading = true);

    try {
      final permission = await FlutterContacts.permissions.request(
        PermissionType.read,
      );

      if (permission == PermissionStatus.granted) {
        final result = await FlutterContacts.getAll(
          properties: {ContactProperty.phone},
        );

        if (!mounted) return;
        setState(() => contacts = result);
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Kontaktlarga ruxsat berilmadi'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Xatolik: $e')),
      );
    }

    if (mounted) {
      setState(() => loading = false);
    }
  }

  @override
  void initState() {
    super.initState();
    loadContacts();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = contacts.where((contact) {
      return contact.displayName.toLowerCase().contains(
        search.toLowerCase(),
      );
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'MIVO',
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.bold,
            color: Color(0xFF8B83FF),
          ),
        ),
        actions: [
          IconButton(
            onPressed: loadContacts,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              onChanged: (value) {
                setState(() => search = value);
              },
              decoration: InputDecoration(
                hintText: 'Kontakt qidirish...',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: const Color(0xFF202433),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              children: [
                const Text(
                  'Kontaktlar',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                Text('${filtered.length} ta'),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? const Center(
                        child: Text('Kontaktlar topilmadi'),
                      )
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final contact = filtered[index];
                          final phone = contact.phones.isNotEmpty
                              ? contact.phones.first.number
                              : 'Raqam mavjud emas';

                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor:
                                  const Color(0xFF6C63FF),
                              child: Text(
                                contact.displayName.isNotEmpty
                                    ? contact.displayName[0]
                                        .toUpperCase()
                                    : '?',
                              ),
                            ),
                            title: Text(contact.displayName),
                            subtitle: Text(phone),
                            trailing: const Icon(
                              Icons.phone,
                              color: Color(0xFF8B83FF),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
