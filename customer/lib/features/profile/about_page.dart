import 'package:flutter/material.dart';

import '../../app/config.dart';
import '../../app/theme.dart';
import '../../widgets/common.dart';

const appVersion = '0.1.0';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    return Scaffold(
      appBar: AppBar(title: const Text('About Trim')),
      body: ListView(padding: const EdgeInsets.all(TrimSpace.s5), children: [
        const Center(child: TrimLogo(height: 72)),
        const SizedBox(height: TrimSpace.s2),
        Center(child: Text('A TokenBurners product', style: t.bodySmall)),
        Center(child: Text('Version $appVersion', style: t.bodySmall)),
        const SizedBox(height: TrimSpace.s5),
        Text(
            'Trim helps you find salons near you, book a slot without phone calls and get '
            'hairstyle ideas that suit your face. You pay the salon directly after your visit.',
            style: t.bodyLarge),
        const SizedBox(height: TrimSpace.s4),
        Container(
          padding: const EdgeInsets.all(TrimSpace.s3),
          decoration: BoxDecoration(color: p.infoSoft, borderRadius: TrimRadius.mdAll),
          child: const Text(
              'Style Studio runs on your phone. Your face photo is processed on the device and '
              'is not uploaded. Suggestions are ideas, not a guarantee.'),
        ),
        const SizedBox(height: TrimSpace.s5),
        Text('Operated by', style: t.titleSmall),
        Text(AppConfig.operatorLine, style: t.bodyMedium),
        const SizedBox(height: TrimSpace.s3),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.mail_outline),
          title: const Text(AppConfig.contactEmail),
          subtitle: const Text('Support and feedback'),
          onTap: () => openUrl('mailto:${AppConfig.contactEmail}'),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.language),
          title: const Text('tokenburners.co.in'),
          onTap: () => openUrl(AppConfig.tokenBurnersUrl),
        ),
        const SizedBox(height: TrimSpace.s3),
        OutlinedButton(
            onPressed: () => showLicensePage(
                context: context, applicationName: 'Trim', applicationVersion: appVersion),
            child: const Text('Open-source licences')),
      ]),
    );
  }
}

class LegalPage extends StatelessWidget {
  const LegalPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Legal and policies')),
      body: ListView(children: [
        for (final l in legalLinks)
          ListTile(
            minTileHeight: 56,
            title: Text(l.title),
            trailing: const Icon(Icons.open_in_new, size: 20),
            onTap: () => openUrl(l.url),
          ),
        Padding(
          padding: const EdgeInsets.all(TrimSpace.s4),
          child: Text('Opens in your browser at ${AppConfig.websiteUrl}',
              style: Theme.of(context).textTheme.bodySmall),
        ),
      ]),
    );
  }
}
