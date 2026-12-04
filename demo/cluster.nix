{ kix, packages }:

kix.buildCluster {
  modules = [
    kix.flavors.kind
    (
      { ref, ... }:
      {
        # The kind cluster already runs Cilium. Kix writes the network policies.
        networkPolicy.enable = true;
        cluster.roles.cni.binding = "shadowable";
        instances.kube-system = {
          platform-cilium.package = kix.mkImport {
            roles = [ "cni" ];
            out.helmChartConfig = null;
          };
          cilium.package = packages.experimental.cilium;
        };

        instances.cnpg-system.cnpg-operator.package = packages.cnpg-operator;

        instances.shop = {
          db.package = packages.cnpg-cluster;
          web = {
            package = import ./web.nix;
            config.banner = "Welcome to the shop";
          };
        };
      }
    )
  ];
}
