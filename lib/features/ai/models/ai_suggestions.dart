import 'package:flutter/material.dart';

class AiSuggestion {
  const AiSuggestion(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Starter questions for the chat screen, picked from the user's workspace.
abstract final class AiSuggestions {
  static const _projectManagement = [
    AiSuggestion('What is pending for me today?', Icons.today_rounded),
    AiSuggestion('Show my overdue tasks', Icons.alarm_rounded),
    AiSuggestion('How are my projects progressing?', Icons.insights_rounded),
    AiSuggestion('Which daily reports are missing today?', Icons.calendar_month_rounded),
    AiSuggestion('What is waiting for my approval?', Icons.fact_check_rounded),
    AiSuggestion('Which projects are on hold?', Icons.pause_circle_rounded),
  ];

  static const _procurement = [
    AiSuggestion('What is waiting for my approval?', Icons.fact_check_rounded),
    AiSuggestion('How many requisitions are pending?', Icons.request_quote_rounded),
    AiSuggestion('Show the latest purchase orders', Icons.shopping_bag_rounded),
    AiSuggestion('Which rate comparatives need revision?', Icons.analytics_rounded),
    AiSuggestion('Which deliveries are still pending?', Icons.local_shipping_rounded),
    AiSuggestion('Give me my procurement summary', Icons.dashboard_rounded),
  ];

  static const _inventory = [
    AiSuggestion('Show current stock levels', Icons.warehouse_rounded),
    AiSuggestion('Is cement in stock?', Icons.inventory_2_rounded),
    AiSuggestion('Give me my overview', Icons.dashboard_rounded),
    AiSuggestion('Do I have unread notifications?', Icons.notifications_active_rounded),
  ];

  static const _organisation = [
    AiSuggestion('How many users are there, by role?', Icons.groups_rounded),
    AiSuggestion('How many tasks does each project have?', Icons.engineering_rounded),
    AiSuggestion('How many vendors do we have?', Icons.storefront_rounded),
  ];

  static const general = [
    AiSuggestion('Draft a polite follow-up to a vendor', Icons.edit_note_rounded),
    AiSuggestion('Explain what a rate comparative is', Icons.lightbulb_rounded),
  ];

  static List<AiSuggestion> forWorkspace(String workspace) => [
        ...switch (workspace) {
          'project_management' => _projectManagement,
          'inventory' => _inventory,
          _ => _procurement,
        },
        ..._organisation,
        ...general,
      ];
}
