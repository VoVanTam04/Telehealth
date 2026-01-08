import 'package:flutter/material.dart';

class AppointmentsFilter extends StatelessWidget {
  final Function(String) onFilterSelected;

  AppointmentsFilter({required this.onFilterSelected});

  @override
  Widget build(BuildContext context) {
    return DropdownButton<String>(
      hint: Text('Filter by status'),
      items: [
        DropdownMenuItem(value: 'Upcoming', child: Text('Upcoming')),
        DropdownMenuItem(value: 'Completed', child: Text('Completed')),
        DropdownMenuItem(value: 'Cancelled', child: Text('Cancelled')),
      ],
      onChanged: (value) {
        if (value != null) {
          onFilterSelected(value);
        }
      },
    );
  }
}