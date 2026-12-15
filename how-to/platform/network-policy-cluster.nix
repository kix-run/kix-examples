# how-to-platform-network-policy: derive policy from a Service dependency.
#
# Recommended reading: 08-namespace-deps and the Cilium installation how-to.
#
# What's new: enable default-deny and generate the allowances required by the
# application dependency graph.

{ kix, packages, ... }:

let
  clientPackage = import ./network-policy-client.nix;
in
kix.buildCluster {
  name = "how-to-platform-network-policy";
  specialArgs = { inherit kix packages; };

  modules = [
    kix.flavors.kind
    (
      { ref, ... }:
      {
        cluster.roles.cni = {
          binding = "absent";
          provider = null;
        };

        # region:networkPolicySettings
        networkPolicy = {
          enable = true;
          defaultDeny = true;
          directions = "both";
        };
        # endregion:networkPolicySettings

        # region:externalWorkloadIntent
        networkPolicy.platformIntents.metrics-agent = {
          scope = "clusterwide";
          targetNamespace = "observability";
          podSelector."app.kubernetes.io/name" = "metrics-agent";
          egress = [
            { to = "dns"; }
            {
              to = "world";
              ports = [
                {
                  port = 443;
                  protocol = "TCP";
                }
              ];
            }
          ];
        };
        # endregion:externalWorkloadIntent

        instances.kube-system.cilium = {
          package = packages.experimental.cilium;
          # The cluster approves what Cilium's pods use on the node.
          approve = {
            appArmorProfile = true;
            capabilities = [
              "NET_ADMIN"
              "NET_RAW"
              "IPC_LOCK"
              "SYS_MODULE"
              "SYS_ADMIN"
              "SYS_RESOURCE"
              "SYSLOG"
              "SYS_PTRACE"
            ];
            hostNetwork = true;
            hostPath = [
              {
                path = "/var/run/cilium";
                write = true;
              }
              {
                path = "/var/run/netns";
                write = true;
              }
              {
                path = "/sys/fs/bpf";
                write = true;
              }
              {
                path = "/proc";
                write = true;
              }
              {
                path = "/run/cilium/cgroupv2";
                write = true;
              }
              {
                path = "/opt/cni/bin";
                write = true;
              }
              {
                path = "/etc/cni/net.d";
                write = true;
              }
              "/lib/modules"
              {
                path = "/run/xtables.lock";
                write = true;
              }
            ];
            hostPorts = [
              9879
              9964
              9234
            ];
            privileged = true;
            seLinuxOptions = [ "spc_t" ];
            seccompProfile = true;
          };
        };

        # region:networkPolicyInstances
        instances.services.backend = {
          package = packages.echo-server;
          config.message = "Hello across a generated network policy!";
        };

        instances.apps.client = {
          package = clientPackage;
          deps.backend = ref.services.backend;
        };
        # endregion:networkPolicyInstances
      }
    )
  ];
}
