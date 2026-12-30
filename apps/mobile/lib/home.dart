import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'properties.dart';
import 'requests.dart';
import 'ui.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.api;
    final account = [
      IconButton(
        icon: const Icon(Icons.person_outline), tooltip: context.t('account'), onPressed: () => open<void>(context, const AccountPage()),
      ),
    ];
    return Load(
      load: api.properties,
      builder: (context, properties, reload) {
        Future<void> refresh() {
          api.changes.value++; // Loads the requests below again too.
          return reload();
        }

        final add = Text(context.t('add_property'));
        void addProperty() => open<void>(context, const PropertyForm());
        if (properties.isEmpty) {
          return PageShell(title: context.t('no_properties'), actions: account, onRefresh: refresh, children: [
            Text(context.t('no_properties_hint')),
            const Panel(children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 24, children: [
                TankPicture('rooftop', width: 110), TankPicture('ground', width: 110),
              ]),
            ]),
            FilledButton(onPressed: addProperty, child: add),
          ]);
        }
        return PageShell(title: context.t('home_title'), actions: account, onRefresh: refresh, children: [
          const RequestActions(),
          // On its own, so a failure here leaves the rest of the page working.
          Load(
            page: false, load: () => api.requests(limit: 3),
            builder: (context, requests, _) => requests.isEmpty
                ? const SizedBox.shrink()
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Heading(context.t('requests')),
                    for (final r in requests) RequestRow(r),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(onPressed: () => open<void>(context, const RequestsPage()), child: Text(context.t('all_requests'))),
                    ),
                  ]),
          ),
          Heading(context.t('properties')),
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final p in properties)
              LinkRow(
                title: p.name, onTap: () => open<void>(context, PropertyPage(p.id)),
                lines: [Text(context.join([context.t(p.type), p.district])), Text(tankCount(p.tankCount, ar: context.app.ar), style: soft)],
              ),
          ]),
          OutlinedButton(onPressed: addProperty, child: add),
        ]);
      },
    );
  }
}

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});
  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> with Saving {
  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return PageShell(title: context.t('account'), children: [
      Facts([(context.t('your_name'), app.me?.name ?? ''), (context.t('mobile'), ltr(app.me?.phone ?? ''))]),
      OutlinedButton(onPressed: app.switchLanguage, child: Text(app.ar ? 'English' : 'العربية')),
      TextButton(onPressed: busy ? null : () => run(app.signOut), child: Text(context.t('sign_out'))),
    ]);
  }
}
