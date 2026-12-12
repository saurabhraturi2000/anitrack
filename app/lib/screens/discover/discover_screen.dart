import 'package:anitrack/screens/discover/discover_anime_view.dart';
import 'package:anitrack/screens/discover/discover_manga_view.dart';
import 'package:anitrack/widgets/media_type_app_bar.dart';
import 'package:flutter/material.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: MediaTab.values.length, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: MediaTypeAppBar(
        selected: MediaTab.values[_tabController.index],
        onChanged: (type) => _tabController.animateTo(type.index),
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: TabBarView(
          controller: _tabController,
          children: const [DiscoverAnimeView(), DiscoverMangaView()],
        ),
      ),
    );
  }
}
