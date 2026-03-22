import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/engagement_content_service.dart';

class AnnouncementTrainingScreen extends StatefulWidget {
  final bool canManage;

  const AnnouncementTrainingScreen({
    super.key,
    this.canManage = false,
  });

  @override
  State<AnnouncementTrainingScreen> createState() =>
      _AnnouncementTrainingScreenState();
}

class _AnnouncementTrainingScreenState extends State<AnnouncementTrainingScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String _dateLabel(DateTime? date) {
    if (date == null) {
      return '-';
    }
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    final h = date.hour.toString().padLeft(2, '0');
    final min = date.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $h:$min';
  }

  Future<void> _openUrl(String raw) async {
    final value = raw.trim();
    if (value.isEmpty) {
      return;
    }
    final uri = Uri.tryParse(value);
    if (uri == null) {
      return;
    }
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _openAddBannerDialog() async {
    final titleController = TextEditingController();
    final messageController = TextEditingController();
    var selectedType = 'ANNOUNCEMENT';
    DateTime? startDate;
    DateTime? endDate;
    var isActive = true;

    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Add Banner'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(
                        labelText: 'Title',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: messageController,
                      minLines: 3,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Message / Offer / Announcement',
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedType,
                      decoration: const InputDecoration(labelText: 'Type'),
                      items: const [
                        DropdownMenuItem(
                          value: 'ANNOUNCEMENT',
                          child: Text('ANNOUNCEMENT'),
                        ),
                        DropdownMenuItem(
                          value: 'NOTIFICATION',
                          child: Text('NOTIFICATION'),
                        ),
                        DropdownMenuItem(
                          value: 'OFFER',
                          child: Text('OFFER'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        setDialogState(() {
                          selectedType = value;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      value: isActive,
                      onChanged: (value) {
                        setDialogState(() {
                          isActive = value;
                        });
                      },
                      title: const Text('Active'),
                      contentPadding: EdgeInsets.zero,
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: DateTime.now(),
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2100),
                              );
                              if (picked == null) {
                                return;
                              }
                              setDialogState(() {
                                startDate = DateTime(
                                  picked.year,
                                  picked.month,
                                  picked.day,
                                  0,
                                  0,
                                );
                              });
                            },
                            child: Text(
                              startDate == null
                                  ? 'Start Date'
                                  : 'Start: ${_dateLabel(startDate)}',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: DateTime.now(),
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2100),
                              );
                              if (picked == null) {
                                return;
                              }
                              setDialogState(() {
                                endDate = DateTime(
                                  picked.year,
                                  picked.month,
                                  picked.day,
                                  23,
                                  59,
                                );
                              });
                            },
                            child: Text(
                              endDate == null
                                  ? 'End Date'
                                  : 'End: ${_dateLabel(endDate)}',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context, {
                      'title': titleController.text.trim(),
                      'message': messageController.text.trim(),
                      'type': selectedType,
                      'isActive': isActive,
                      'startAt': startDate,
                      'endAt': endDate,
                    });
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    titleController.dispose();
    messageController.dispose();

    if (payload == null) {
      return;
    }

    try {
      await EngagementContentService.addBanner(
        title: payload['title'] as String? ?? '',
        message: payload['message'] as String? ?? '',
        type: payload['type'] as String? ?? 'ANNOUNCEMENT',
        isActive: payload['isActive'] == true,
        startAt: payload['startAt'] as DateTime?,
        endAt: payload['endAt'] as DateTime?,
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Banner add ho gaya.')),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _openAddTrainingDialog() async {
    final titleController = TextEditingController();
    final summaryController = TextEditingController();
    final textController = TextEditingController();
    final urlController = TextEditingController();
    var selectedType = 'TEXT';
    var isActive = true;

    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Add Training Content'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(labelText: 'Title'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: summaryController,
                      minLines: 2,
                      maxLines: 3,
                      decoration: const InputDecoration(labelText: 'Summary'),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedType,
                      decoration:
                          const InputDecoration(labelText: 'Content Type'),
                      items: const [
                        DropdownMenuItem(value: 'TEXT', child: Text('TEXT')),
                        DropdownMenuItem(value: 'VIDEO', child: Text('VIDEO')),
                        DropdownMenuItem(
                          value: 'DOCUMENT',
                          child: Text('DOCUMENT'),
                        ),
                        DropdownMenuItem(value: 'LINK', child: Text('LINK')),
                      ],
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        setDialogState(() {
                          selectedType = value;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: textController,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Training Text (optional)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: urlController,
                      decoration: const InputDecoration(
                        labelText: 'URL (optional)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      value: isActive,
                      onChanged: (value) {
                        setDialogState(() {
                          isActive = value;
                        });
                      },
                      title: const Text('Active'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context, {
                      'title': titleController.text.trim(),
                      'summary': summaryController.text.trim(),
                      'contentType': selectedType,
                      'contentText': textController.text.trim(),
                      'contentUrl': urlController.text.trim(),
                      'isActive': isActive,
                    });
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    titleController.dispose();
    summaryController.dispose();
    textController.dispose();
    urlController.dispose();

    if (payload == null) {
      return;
    }

    try {
      await EngagementContentService.addTraining(
        title: payload['title'] as String? ?? '',
        summary: payload['summary'] as String? ?? '',
        contentType: payload['contentType'] as String? ?? 'TEXT',
        contentText: payload['contentText'] as String? ?? '',
        contentUrl: payload['contentUrl'] as String? ?? '',
        isActive: payload['isActive'] == true,
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Training content add ho gaya.')),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _openEditBannerDialog(EngagementBanner item) async {
    final titleController = TextEditingController(text: item.title);
    final messageController = TextEditingController(text: item.message);
    final allowedTypes = <String>{
      'ANNOUNCEMENT',
      'NOTIFICATION',
      'OFFER',
    };
    var selectedType = allowedTypes.contains(item.type.toUpperCase())
        ? item.type
        : 'ANNOUNCEMENT';
    DateTime? startDate = item.startAt;
    DateTime? endDate = item.endAt;
    var isActive = item.isActive;

    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Edit Banner'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(labelText: 'Title'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: messageController,
                      minLines: 3,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Message / Offer / Announcement',
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedType,
                      decoration: const InputDecoration(labelText: 'Type'),
                      items: const [
                        DropdownMenuItem(
                          value: 'ANNOUNCEMENT',
                          child: Text('ANNOUNCEMENT'),
                        ),
                        DropdownMenuItem(
                          value: 'NOTIFICATION',
                          child: Text('NOTIFICATION'),
                        ),
                        DropdownMenuItem(value: 'OFFER', child: Text('OFFER')),
                      ],
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        setDialogState(() {
                          selectedType = value;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      value: isActive,
                      onChanged: (value) {
                        setDialogState(() {
                          isActive = value;
                        });
                      },
                      title: const Text('Active'),
                      contentPadding: EdgeInsets.zero,
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: startDate ?? DateTime.now(),
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2100),
                              );
                              if (picked == null) {
                                return;
                              }
                              setDialogState(() {
                                startDate = DateTime(
                                  picked.year,
                                  picked.month,
                                  picked.day,
                                  0,
                                  0,
                                );
                              });
                            },
                            child: Text(
                              startDate == null
                                  ? 'Start Date'
                                  : 'Start: ${_dateLabel(startDate)}',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: endDate ?? DateTime.now(),
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2100),
                              );
                              if (picked == null) {
                                return;
                              }
                              setDialogState(() {
                                endDate = DateTime(
                                  picked.year,
                                  picked.month,
                                  picked.day,
                                  23,
                                  59,
                                );
                              });
                            },
                            child: Text(
                              endDate == null
                                  ? 'End Date'
                                  : 'End: ${_dateLabel(endDate)}',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context, {
                      'title': titleController.text.trim(),
                      'message': messageController.text.trim(),
                      'type': selectedType,
                      'isActive': isActive,
                      'startAt': startDate,
                      'endAt': endDate,
                    });
                  },
                  child: const Text('Update'),
                ),
              ],
            );
          },
        );
      },
    );

    titleController.dispose();
    messageController.dispose();

    if (payload == null) {
      return;
    }

    try {
      await EngagementContentService.updateBanner(
        id: item.id,
        title: payload['title'] as String? ?? '',
        message: payload['message'] as String? ?? '',
        type: payload['type'] as String? ?? 'ANNOUNCEMENT',
        isActive: payload['isActive'] == true,
        startAt: payload['startAt'] as DateTime?,
        endAt: payload['endAt'] as DateTime?,
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Banner update ho gaya.')),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _deleteBanner(EngagementBanner item) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete Banner'),
          content: Text('"${item.title}" delete karna hai?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626)),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (shouldDelete != true) {
      return;
    }

    try {
      await EngagementContentService.deleteBanner(id: item.id);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Banner delete ho gaya.')),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _repostBanner(EngagementBanner item) async {
    try {
      await EngagementContentService.repostBanner(item: item);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Banner repost ho gaya.')),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _openEditTrainingDialog(TrainingContentItem item) async {
    final titleController = TextEditingController(text: item.title);
    final summaryController = TextEditingController(text: item.summary);
    final textController = TextEditingController(text: item.contentText);
    final urlController = TextEditingController(text: item.contentUrl);
    final allowedTypes = <String>{'TEXT', 'VIDEO', 'DOCUMENT', 'LINK'};
    var selectedType = allowedTypes.contains(item.contentType.toUpperCase())
        ? item.contentType
        : 'TEXT';
    var isActive = item.isActive;

    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Edit Training Content'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(labelText: 'Title'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: summaryController,
                      minLines: 2,
                      maxLines: 3,
                      decoration: const InputDecoration(labelText: 'Summary'),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedType,
                      decoration:
                          const InputDecoration(labelText: 'Content Type'),
                      items: const [
                        DropdownMenuItem(value: 'TEXT', child: Text('TEXT')),
                        DropdownMenuItem(value: 'VIDEO', child: Text('VIDEO')),
                        DropdownMenuItem(
                          value: 'DOCUMENT',
                          child: Text('DOCUMENT'),
                        ),
                        DropdownMenuItem(value: 'LINK', child: Text('LINK')),
                      ],
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        setDialogState(() {
                          selectedType = value;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: textController,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Training Text (optional)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: urlController,
                      decoration: const InputDecoration(
                        labelText: 'URL (optional)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      value: isActive,
                      onChanged: (value) {
                        setDialogState(() {
                          isActive = value;
                        });
                      },
                      title: const Text('Active'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context, {
                      'title': titleController.text.trim(),
                      'summary': summaryController.text.trim(),
                      'contentType': selectedType,
                      'contentText': textController.text.trim(),
                      'contentUrl': urlController.text.trim(),
                      'isActive': isActive,
                    });
                  },
                  child: const Text('Update'),
                ),
              ],
            );
          },
        );
      },
    );

    titleController.dispose();
    summaryController.dispose();
    textController.dispose();
    urlController.dispose();

    if (payload == null) {
      return;
    }

    try {
      await EngagementContentService.updateTraining(
        id: item.id,
        title: payload['title'] as String? ?? '',
        summary: payload['summary'] as String? ?? '',
        contentType: payload['contentType'] as String? ?? 'TEXT',
        contentText: payload['contentText'] as String? ?? '',
        contentUrl: payload['contentUrl'] as String? ?? '',
        isActive: payload['isActive'] == true,
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Training update ho gaya.')),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _deleteTraining(TrainingContentItem item) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete Training'),
          content: Text('"${item.title}" delete karna hai?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626)),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (shouldDelete != true) {
      return;
    }

    try {
      await EngagementContentService.deleteTraining(id: item.id);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Training delete ho gaya.')),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _repostTraining(TrainingContentItem item) async {
    try {
      await EngagementContentService.repostTraining(item: item);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Training repost ho gaya.')),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Widget _metaChip(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$label: $value',
        style: const TextStyle(
          color: Color(0xFF334155),
          fontWeight: FontWeight.w600,
          fontSize: 11,
        ),
      ),
    );
  }

  Widget _bannerTab() {
    return StreamBuilder<List<EngagementBanner>>(
      stream: EngagementContentService.bannersStream(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Banner load failed: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final now = DateTime.now();
        final allItems = snapshot.data ?? const <EngagementBanner>[];
        final items = widget.canManage
            ? allItems
            : allItems
                .where(
                  (item) => EngagementContentService.isBannerVisibleNow(item,
                      now: now),
                )
                .toList();

        if (items.isEmpty) {
          return const Center(
            child: Text('Abhi koi active banner / offer available nahi hai.'),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final item = items[index];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: const TextStyle(
                              color: Color(0xFF0F172A),
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE2E8F0),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            item.type,
                            style: const TextStyle(
                              color: Color(0xFF334155),
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item.message,
                      style: const TextStyle(
                        color: Color(0xFF334155),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _metaChip(
                          'Start',
                          item.startAt == null
                              ? 'Immediate'
                              : _dateLabel(item.startAt),
                        ),
                        _metaChip(
                          'End',
                          item.endAt == null
                              ? 'No expiry'
                              : _dateLabel(item.endAt),
                        ),
                        _metaChip('By', item.createdByName),
                      ],
                    ),
                    if (widget.canManage) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Text(
                            'Active',
                            style: TextStyle(
                              color: Color(0xFF475569),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Switch(
                            value: item.isActive,
                            onChanged: (value) {
                              EngagementContentService.setBannerActive(
                                id: item.id,
                                isActive: value,
                              );
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => _openEditBannerDialog(item),
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            label: const Text('Edit'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _deleteBanner(item),
                            icon: const Icon(Icons.delete_outline, size: 16),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFB91C1C),
                              side: const BorderSide(color: Color(0xFFFCA5A5)),
                            ),
                            label: const Text('Delete'),
                          ),
                          FilledButton.icon(
                            onPressed: () => _repostBanner(item),
                            icon: const Icon(Icons.repeat_rounded, size: 16),
                            label: const Text('Repost'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _trainingTab() {
    return StreamBuilder<List<TrainingContentItem>>(
      stream: EngagementContentService.trainingStream(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Training load failed: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final allItems = snapshot.data ?? const <TrainingContentItem>[];
        final items = widget.canManage
            ? allItems
            : allItems.where((item) => item.isActive).toList();

        if (items.isEmpty) {
          return const Center(
            child: Text('Training content abhi available nahi hai.'),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final item = items[index];
            final hasUrl = item.contentUrl.trim().isNotEmpty;
            final hasText = item.contentText.trim().isNotEmpty;

            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: const TextStyle(
                              color: Color(0xFF0F172A),
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE2E8F0),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            item.contentType,
                            style: const TextStyle(
                              color: Color(0xFF334155),
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item.summary,
                      style: const TextStyle(
                        color: Color(0xFF334155),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (hasText) ...[
                      const SizedBox(height: 8),
                      Text(
                        item.contentText,
                        style: const TextStyle(
                          color: Color(0xFF475569),
                          fontSize: 13,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _metaChip('Created', _dateLabel(item.createdAt)),
                        _metaChip('By', item.createdByName),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (hasUrl)
                          FilledButton.icon(
                            onPressed: () => _openUrl(item.contentUrl),
                            icon: const Icon(Icons.open_in_new_rounded),
                            label: const Text('Open Content'),
                          ),
                        if (widget.canManage)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'Active',
                                style: TextStyle(
                                  color: Color(0xFF475569),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Switch(
                                value: item.isActive,
                                onChanged: (value) {
                                  EngagementContentService.setTrainingActive(
                                    id: item.id,
                                    isActive: value,
                                  );
                                },
                              ),
                            ],
                          ),
                      ],
                    ),
                    if (widget.canManage) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => _openEditTrainingDialog(item),
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            label: const Text('Edit'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _deleteTraining(item),
                            icon: const Icon(Icons.delete_outline, size: 16),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFB91C1C),
                              side: const BorderSide(color: Color(0xFFFCA5A5)),
                            ),
                            label: const Text('Delete'),
                          ),
                          FilledButton.icon(
                            onPressed: () => _repostTraining(item),
                            icon: const Icon(Icons.repeat_rounded, size: 16),
                            label: const Text('Repost'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Announcements & Training'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Banners'),
            Tab(text: 'Training'),
          ],
        ),
        actions: [
          if (widget.canManage)
            PopupMenuButton<String>(
              tooltip: 'Add Content',
              onSelected: (value) async {
                if (value == 'banner') {
                  await _openAddBannerDialog();
                  return;
                }
                if (value == 'training') {
                  await _openAddTrainingDialog();
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: 'banner',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.campaign_outlined),
                    title: Text('Add Banner'),
                  ),
                ),
                PopupMenuItem(
                  value: 'training',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.school_outlined),
                    title: Text('Add Training'),
                  ),
                ),
              ],
            ),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _bannerTab(),
          _trainingTab(),
        ],
      ),
    );
  }
}
