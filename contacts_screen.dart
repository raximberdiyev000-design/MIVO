
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_contacts/flutter_contacts.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key});

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  List<Contact> contacts = [];
  bool loading = true;
  String error = '';

  @override
  void initState() {
    super.initState();
    loadContacts();
  }

  Future<void> loadContacts() async {
    setState(() {
      loading = true;
      error = '';
    });

    try {
      final permission = await Permission.contacts.request();

      if (!permission.isGranted) {
        setState(() {
          error = 'Kontaktlarga ruxsat berilmadi';
          loading = false;
        });
        return;
      }

      final result = await FlutterContacts.getContacts(
        withProperties: true,
        withPhoto: true,
      );

      if (!mounted) return;

      setState(() {
        contacts = result;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = 'Xatolik: $e';
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101820),
      appBar: AppBar(
        backgroundColor: const Color(0xFF101820),
        foregroundColor: Colors.white,
        title: const Text('Kontaktlar'),
        actions: [
          IconButton(
            onPressed: loadContacts,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error.isNotEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        error,
                        style: const TextStyle(color: Colors.white),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: loadContacts,
                        child: const Text('Qayta urinish'),
                      ),
                    ],
                  ),
                )
              : contacts.isEmpty
                  ? const Center(
                      child: Text(
                        'Kontaktlar topilmadi',
                        style: TextStyle(color: Colors.white),
                      ),
                    )
                  : ListView.builder(
                      itemCount: contacts.length,
                      itemBuilder: (context, index) {
                        final contact = contacts[index];
                        final phone = contact.phones.isNotEmpty
                            ? contact.phones.first.number
                            : 'Raqam mavjud emas';

                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: const Color(0xFF00BFA5),
                            child: Text(
                              contact.displayName.isNotEmpty
                                  ? contact.displayName[0].toUpperCase()
                                  : '?',
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                          title: Text(
                            contact.displayName,
                            style: const TextStyle(color: Colors.white),
                          ),
                          subtitle: Text(
                            phone,
                            style: const TextStyle(color: Colors.white70),
                          ),
                        );
                      },
                    ),
    );
  }
}
