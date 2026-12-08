import 'package:flutter/material.dart';

/// Dropdown entry that is shown but cannot be picked while [locked] (not set up yet).
DropdownMenuItem<String> lockableMenuItem(String item, {bool locked = false}) => DropdownMenuItem(
      value: item,
      enabled: !locked,
      child: locked
          ? Row(children: [
              Expanded(child: Text(item, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.grey[400]))),
              Icon(Icons.lock_outline_rounded, size: 16, color: Colors.grey[400]),
            ])
          : Text(item, overflow: TextOverflow.ellipsis),
    );
