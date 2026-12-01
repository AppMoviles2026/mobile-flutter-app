import 'package:material_ui/material_ui.dart';

import '../core/presentation/ui.dart';
import '../features/campaign/domain/campaign.dart';
import '../features/campaign/presentation/campaign_screens.dart';
import '../features/campaign/presentation/campaign_view_model.dart';
import '../features/campaign/presentation/proposal_screens.dart';
import 'connected_workspace.dart';
import '../features/identity/presentation/business_profile_screen.dart';
import '../features/identity/domain/identity.dart';
import '../features/identity/presentation/profile_screens.dart';
import 'dependencies.dart';

class PrivateShell extends StatefulWidget {
  const PrivateShell(
    this.dependencies,
    this.campaigns,
    this.social, {
    super.key,
  });
  final Dependencies dependencies;
  final CampaignViewModel campaigns;
  final SocialViewModel social;

  @override
  State<PrivateShell> createState() => _PrivateShellState();
}

class _PrivateShellState extends State<PrivateShell>
    with FormStateActions<PrivateShell> {
  int tab = 0;
  late final connected = ConnectedWorkspace(
    widget.dependencies,
    widget.dependencies.session.session!,
  );

  @override
  void initState() {
    super.initState();
    widget.campaigns.applicants = connected.applicants;
    widget.campaigns.proposeAgreement = (application) async {
      await connected.collaborationScreen.propose(context, application);
    };
  }

  @override
  Widget build(BuildContext context) {
    final deps = widget.dependencies;
    return ListenableBuilder(
      listenable: deps.session,
      builder: (context, _) {
        final account = deps.session.session?.account;
        if (account == null) return const SizedBox.shrink();
        final brand = account.isBrand;
        return Scaffold(
          appBar: AppBar(
            title: Text(
              '${account.name} • ${brand ? 'Empresa' : 'Creador'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => run(deps.session.signOut),
                child: const Text('Cerrar sesión'),
              ),
            ],
            bottom: error == null
                ? null
                : PreferredSize(
                    preferredSize: const Size.fromHeight(55),
                    child: Notice(error!, error: true),
                  ),
          ),
          body: switch (tab) {
            1 => CampaignList(widget.campaigns, brand),
            2 => connected.collaborationScreen,
            3 => AccountScreen(
              deps.session,
              widget.social,
              onBusinessProfile: () => openPage(
                context,
                BusinessProfileScreen(
                  connected.businessProfile,
                  deps.session.refreshAccount,
                ),
              ),
            ),
            _ => Dashboard(
              account,
              widget.campaigns,
              () => setState(() => tab = 1),
              () => setState(() => tab = 3),
              () => openPage(context, connected.billingScreen()),
            ),
          },
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: (value) => setState(() => tab = value),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.home_outlined),
                label: 'Inicio',
              ),
              NavigationDestination(
                icon: Icon(brand ? Icons.campaign_outlined : Icons.search),
                label: brand ? 'Campañas' : 'Explorar',
              ),
              const NavigationDestination(
                icon: Icon(Icons.handshake_outlined),
                label: 'Colaborar',
              ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline),
                label: 'Perfil',
              ),
            ],
          ),
        );
      },
    );
  }
}

class Dashboard extends StatefulWidget {
  const Dashboard(
    this.account,
    this.model,
    this.openCampaigns,
    this.openProfile,
    this.openBilling, {
    super.key,
  });
  final Account account;
  final CampaignViewModel model;
  final VoidCallback openCampaigns, openProfile, openBilling;

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  late Future<int> total;
  Future<List<Campaign>>? opportunities;

  @override
  void initState() {
    super.initState();
    load();
    widget.model.addListener(reload);
  }

  void load() {
    final model = widget.model;
    if (widget.account.isBrand) {
      total = model.campaigns.mine(0, size: 1).then((page) => page.total);
    } else {
      total = model.applications
          .applications(0, size: 1)
          .then((page) => page.total);
      opportunities = model.campaigns
          .published(0, size: 5)
          .then((page) => page.items);
    }
  }

  void reload() => setState(load);

  @override
  void dispose() {
    widget.model.removeListener(reload);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brand = widget.account.isBrand;
    return Screen(
      'Hola, ${widget.account.name}',
      embedded: true,
      subtitle: brand
          ? 'Gestiona tus campañas desde un solo lugar.'
          : 'Encuentra oportunidades y sigue tus postulaciones.',
      children: [
        AsyncContent(
          total,
          (value) => [
            Panel(
              'Tu actividad',
              tint: true,
              children: [
                Text(
                  '$value ${brand ? 'campañas propias' : 'postulaciones propias'}',
                ),
              ],
            ),
          ],
          retry: reload,

          load: () => widget.account.isBrand
              ? widget.model.campaigns
                    .mine(0, size: 1)
                    .then((page) => page.total)
              : widget.model.applications
                    .applications(0, size: 1)
                    .then((page) => page.total),
        ),
        ActionButton(
          brand ? 'Mis campañas' : 'Explorar campañas',
          widget.openCampaigns,
        ),
        if (!brand)
          ActionButton(
            'Mis postulaciones',
            () => openPage(context, ProposalList(widget.model)),
            secondary: true,
          ),
        ActionButton('Mi perfil', widget.openProfile, secondary: true),
        ActionButton(
          brand ? 'Pagos y suscripción' : 'Cuenta receptora',
          widget.openBilling,
          secondary: true,
        ),
        if (opportunities != null)
          AsyncContent(
            opportunities!,
            (items) => [
              const Text(
                'Oportunidades recientes',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
              ),
              if (items.isEmpty) const Notice('No hay campañas publicadas.'),
              for (final campaign in items)
                CampaignCard(
                  campaign,
                  () => openPage(
                    context,
                    CampaignDetail(widget.model, campaign.id, brand: false),
                  ),
                ),
            ],
            retry: reload,

            load: () => widget.model.campaigns
                .published(0, size: 5)
                .then((page) => page.items),
          ),
      ],
    );
  }
}
