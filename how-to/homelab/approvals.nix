# Pod Security approvals for the homelab clusters.
#
# Cilium, node-exporter and the loki-logs agent run on every node and need
# access to the host that the baseline Pod Security level does not allow.
# Kix stops the build until the cluster approves each such setting on the
# instance, so the cluster owner sees and accepts what these pods can do on
# the node. Each value is the one `kix check` printed on its `Set:` line.
#
# Cilium and the loki-logs agent also run as root, which the
# `security.nonRoot` scorecard rule reports. base.nix raises every rule to
# error, so these modules accept that finding for the two instances.
#
# `cilium` is for every homelab cluster. `monitoring` is for the clusters
# that turn on the monitoring module, and base.nix imports it.

{
  cilium = {
    instances.kube-system.cilium.approve = {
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
    scorecard.exceptions = [
      {
        rule = "security.nonRoot";
        instance = "kube-system/cilium";
        accept = true;
        reason = "The agent loads BPF programs and writes the node's CNI configuration as root.";
      }
    ];
  };

  monitoring = {
    instances.monitoring-system.node-exporter.approve = {
      hostNetwork = true;
      hostPID = true;
      hostPath = [ "/" ];
    };
    instances.monitoring-system.loki-logs.approve = {
      hostPath = [
        "/var/log"
        {
          path = "/var/lib/vector/monitoring-system.loki-logs";
          write = true;
        }
      ];
    };
    scorecard.exceptions = [
      {
        rule = "security.nonRoot";
        instance = "monitoring-system/loki-logs";
        accept = true;
        reason = "The kubelet writes pod logs as root with mode 0640.";
      }
    ];
  };
}
