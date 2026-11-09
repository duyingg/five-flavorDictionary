import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../app/app_routes.dart';
import '../../core/widgets/common_widgets.dart';

class SolarTermsSection extends StatelessWidget {
  const SolarTermsSection({required this.content, super.key});
  final String content;
  @override
  Widget build(BuildContext context) {
    final lines = content.split('\n');
    final rows = lines
        .where((line) => line.contains('|'))
        .map((e) => e.split('|'))
        .toList();
    final songStart = lines.indexWhere((e) => e.trim() == '节气歌');
    final song =
        songStart < 0 ? '' : lines.skip(songStart + 1).join('\n').trim();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      LayoutBuilder(builder: (context, constraints) {
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: rows.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            childAspectRatio: constraints.maxWidth >= 600 ? 2.25 : 1.15,
            crossAxisSpacing: 9,
            mainAxisSpacing: 9,
          ),
          itemBuilder: (context, index) {
            final row = rows[index];
            return OutlinedButton(
              key: ValueKey('solar-term-${row.first}'),
              onPressed: () => context.push(AppRoutes.solarTerm(row.first)),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.all(6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(row.first,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                FittedBox(
                  child: Text(row.last,
                      style: TextStyle(
                          fontSize: 12,
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant)),
                ),
              ]),
            );
          },
        );
      }),
      if (song.isNotEmpty) ...[
        const Divider(height: 36),
        Text('节气歌', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Text(song, style: const TextStyle(fontSize: 18, height: 2)),
      ],
    ]);
  }
}

class SolarTermDetailPage extends StatelessWidget {
  const SolarTermDetailPage({required this.name, super.key});

  final String name;

  @override
  Widget build(BuildContext context) {
    final info = _solarTermInfo[name];
    return Scaffold(
      appBar: AppBar(
        title: Text(info == null ? '节气详情' : name),
        actions: [
          IconButton(
            tooltip: '返回首页',
            onPressed: () => context.go(AppRoutes.home),
            icon: const Icon(Icons.home_outlined),
          ),
        ],
      ),
      body: info == null
          ? const EmptyState(title: '未找到该节气', message: '请返回二十四节气页面重新选择')
          : ResponsiveContent(
              maxWidth: 720,
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Text(name,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.displaySmall),
                  const SizedBox(height: 8),
                  Text(info.period,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 22),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('代表含义',
                              style: Theme.of(context).textTheme.titleLarge),
                          const SizedBox(height: 10),
                          Text(info.meaning,
                              style: const TextStyle(height: 1.7)),
                          const Divider(height: 34),
                          Text('节气作用',
                              style: Theme.of(context).textTheme.titleLarge),
                          const SizedBox(height: 10),
                          Text(info.function,
                              style: const TextStyle(height: 1.7)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

typedef _SolarTermInfo = ({
  String period,
  String meaning,
  String function,
});

const _solarTermInfo = <String, _SolarTermInfo>{
  '立春': (
    period: '2月3–5日',
    meaning: '春季开始，阳气渐升，万物由冬藏转向生发。',
    function: '提示安排春耕准备，并留意乍暖还寒的天气变化。'
  ),
  '雨水': (
    period: '2月18–20日',
    meaning: '降水逐渐增多，冰雪开始融化。',
    function: '提示关注土壤墒情、春灌与防湿防寒。'
  ),
  '惊蛰': (
    period: '3月5–7日',
    meaning: '春雷渐起，蛰伏生物开始活动。',
    function: '标志春耕加快，并进入病虫害早期防治阶段。'
  ),
  '春分': (
    period: '3月20–22日',
    meaning: '昼夜大致等长，春季过半。',
    function: '提示作物进入旺盛生长期，需加强水肥管理。'
  ),
  '清明': (
    period: '4月4–6日',
    meaning: '天气清朗、草木繁茂，也是慎终追远的重要时节。',
    function: '适宜春播、植树和踏青，同时承载祭扫纪念功能。'
  ),
  '谷雨': (
    period: '4月19–21日',
    meaning: '春雨滋养谷物，春季接近尾声。',
    function: '提示抓住降水条件播种移栽，并防范倒春寒。'
  ),
  '立夏': (
    period: '5月5–7日',
    meaning: '夏季开始，气温明显升高。',
    function: '提示进入作物快速生长和田间管理的重要阶段。'
  ),
  '小满': (
    period: '5月20–22日',
    meaning: '夏熟作物籽粒渐满，但尚未完全成熟。',
    function: '提示防旱防涝并关注籽粒灌浆。'
  ),
  '芒种': (
    period: '6月5–7日',
    meaning: '有芒作物成熟，夏播进入繁忙期。',
    function: '代表抢收抢种的农事节点，讲求适时完成夏收夏种。'
  ),
  '夏至': (
    period: '6月21–22日',
    meaning: '北半球白昼接近全年最长，盛夏将至。',
    function: '提示防暑、防强对流，并加强作物水分管理。'
  ),
  '小暑': (
    period: '7月6–8日',
    meaning: '暑热开始增强，但尚未达到最盛。',
    function: '提示防暑降温，并防范高温、雷雨对生产生活的影响。'
  ),
  '大暑': (
    period: '7月22–24日',
    meaning: '一年中最炎热的时段之一，高温湿热突出。',
    function: '提示重点防暑、防涝、防台风并保障作物灌溉。'
  ),
  '立秋': (
    period: '8月7–9日',
    meaning: '秋季开始，暑热尚未立即消退。',
    function: '提示作物由生长转向成熟，并关注伏旱与早晚温差。'
  ),
  '处暑': (
    period: '8月22–24日',
    meaning: '暑气逐渐结束，天气由热转凉。',
    function: '提示做好秋收准备并防范阶段性高温和秋雨。'
  ),
  '白露': (
    period: '9月7–9日',
    meaning: '昼夜温差增大，清晨水汽易凝成露。',
    function: '提示及时添衣，并关注晚熟作物的成熟与防寒。'
  ),
  '秋分': (
    period: '9月22–24日',
    meaning: '昼夜再次大致等长，秋季过半。',
    function: '代表秋收、秋耕、秋种集中展开的时段。'
  ),
  '寒露': (
    period: '10月8–9日',
    meaning: '露水更冷，气温继续下降。',
    function: '提示防寒防霜，并推进晚稻等作物收获。'
  ),
  '霜降': (
    period: '10月23–24日',
    meaning: '秋季最后一个节气，部分地区开始出现霜冻。',
    function: '提示收储越冬作物并做好防霜冻措施。'
  ),
  '立冬': (
    period: '11月7–8日',
    meaning: '冬季开始，万物趋于收藏。',
    function: '提示农事转入收尾和越冬管理，生活上注意保暖。'
  ),
  '小雪': (
    period: '11月22–23日',
    meaning: '气温下降，部分地区开始出现初雪。',
    function: '提示防寒保墒，并做好设施农业的保温管理。'
  ),
  '大雪': (
    period: '12月6–8日',
    meaning: '降雪可能增多，寒冷程度进一步加深。',
    function: '提示防冻、防积雪灾害并保护越冬作物。'
  ),
  '冬至': (
    period: '12月21–23日',
    meaning: '北半球白昼接近全年最短，此后白昼渐长。',
    function: '既是重要时令节点，也提示进入严寒阶段并加强冬季养护。'
  ),
  '小寒': (
    period: '1月5–7日',
    meaning: '天气进入严寒期，但通常尚未冷到极点。',
    function: '提示防寒防冻，并检查人畜与设施越冬安全。'
  ),
  '大寒': (
    period: '1月20–21日',
    meaning: '一年中最寒冷的时段之一，二十四节气至此轮回将尽。',
    function: '提示完成冬季防护，并为新一轮春耕生产做准备。'
  ),
};
