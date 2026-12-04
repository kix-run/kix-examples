# The cluster's network: the kind cluster runs Cilium, installed before the
# demo (see README.md), and Kix writes a CiliumNetworkPolicy for every path
# between the instances.
{ kix, packages, ... }:
{
  networkPolicy.enable = true;
  cluster.roles.cni.binding = "shadowable";
  instances.kube-system = {
    platform-cilium.package = kix.mkImport {
      roles = [ "cni" ];
      out.helmChartConfig = null;
    };
    cilium.package = packages.experimental.cilium;
  };
}
