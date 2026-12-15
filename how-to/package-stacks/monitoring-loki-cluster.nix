# how-to-package-monitoring-loki: add Loki to the native monitoring stack.
#
# Recommended reading: how-to-package-monitoring.
#
# What's new: one module option adds a log store, its volume, and the
# Grafana datasource for it.

{ kix, packages, ... }:

kix.buildCluster {
  name = "how-to-package-monitoring-loki";

  specialArgs = { inherit kix packages; };

  modules = [
    kix.flavors.kind
    (
      { config, ... }:
      {
        imports = [ kix.modules.experimental.monitoring ];

        # region:lokiStack
        monitoring = {
          enabled = true;

          # Keep the local example independent of a Grafana volume.
          grafana.persistence.enabled = false;

          # Loki runs beside Grafana on a claim named loki-storage. Grafana
          # gets a Loki datasource, and the module's log shipper sends every
          # pod's logs to it.
          loki = {
            enabled = true;
            storageSize = "5Gi";
          };
        };

        instances.${config.monitoring.namespace} = {
          # Loki's own configuration, merged over the package's.
          loki.config.settings = {
            limits_config.retention_period = "72h";
          };

          # The cluster approves what the log shipper's pods use on the node.
          loki-logs.approve = {
            hostPath = [
              "/var/log"
              {
                path = "/var/lib/vector/monitoring-system.loki-logs";
                write = true;
              }
            ];
          };
        };
        # endregion:lokiStack
      }
    )
    # Grafana's administrator login and the node-exporter approval, as in
    # how-to-package-monitoring.
    {
      instances.monitoring-system.node-exporter.approve = {
        hostNetwork = true;
        hostPID = true;
        hostPath = [ "/" ];
      };
      instances.monitoring-system.grafana-admin = {
        package = packages.secret;
        aliases = [ "grafanaAdmin" ];
        config.stringData = {
          admin-user = "admin";
          admin-password = "development-only-password";
        };
      };
    }
  ];
}
