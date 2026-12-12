import 'package:flutter/material.dart';

import '../models/student.dart';

bool matchesStudentQuery(Student s, String q) {
  final query = q.trim().toLowerCase();
  return query.isEmpty ||
      [
        s.name,
        s.rollId,
        s.phone,
      ].any((value) => value.toLowerCase().contains(query));
}

class StudentSearchField extends StatelessWidget {
  const StudentSearchField({required this.onChanged, super.key});

  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Search students',
      child: TextField(
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search),
          hintText: 'Search name, roll or phone',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }
}
