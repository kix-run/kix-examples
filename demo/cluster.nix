{ kix, packages }:

kix.buildCluster {
  modules = [
    kix.flavors.kind
    (import ./network.nix { inherit kix packages; })
    (
      { ref, ... }:
      {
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
