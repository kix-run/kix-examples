# how-to-package-cilium: install Cilium as the cluster CNI and policy enforcer.
#
# Recommended reading: 12-flavors-capabilities-and-platform-app-boundaries.
#
# What's new: replace a flavor-provided role with a Kix-managed package.

{ kix, packages, ... }:

kix.buildCluster {
  name = "how-to-package-cilium";
  specialArgs = { inherit kix packages; };

  modules = [
    kix.flavors.kind
    {
      # region:ciliumRoleAndPolicy
      # The Kind cluster for this example is created without kindnet, so the
      # CNI role is available for a managed package.
      cluster.roles.cni = {
        binding = "absent";
        provider = null;
      };

      networkPolicy.enable = true;
      # endregion:ciliumRoleAndPolicy

      # region:ciliumInstance
      # Keeps Kind's kube-proxy; the IPAM pool is the kind flavour's
      # cluster.network.podCidr, the podSubnet in kind-cilium.yaml.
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
      # endregion:ciliumInstance
    }
  ];
}
