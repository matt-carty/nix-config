{
  description = "Your new nix config";

  inputs = {
    # Nix ecosystem
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    systems.url = "github:nix-systems/default-linux";

    # Home manager
    home-manager.url = "github:nix-community/home-manager/";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    # Nix hardware
    hardware.url = "github:nixos/nixos-hardware";

    # Sops - not yet implemented
    sops-nix = {
      url = "github:mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Nixvim to set up neovim
    #    nixvim = {
    #      url = "github:nix-community/nixvim";
    #      inputs.nixpkgs.follows = "nixpkgs";
    #    };

    # Optional, if you intend to follow nvf's obsidian-nvim input
    # you must also add it as a flake input.
    #    obsidian-nvim.url = "github:epwalsh/obsidian.nvim";

    # Required, nvf works best and only directly supports flakes
    nvf = {
      url = "github:notashelf/nvf";
      # You can override the input nixpkgs to follow your system's
      # instance of nixpkgs. This is safe to do as nvf does not depend
      # on a binary cache.
      inputs.nixpkgs.follows = "nixpkgs";
      # Optionally, you can also override individual plugins
      # for example:
      #      inputs.obsidian-nvim.follows = "obsidian-nvim"; # <- this will use the obsidian-nvim from your inputs
    };

    # Separate input so Claude Code can be bumped on its own: nix flake update claude-code
    claude-code = {
      url = "github:sadjow/claude-code-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    claude-desktop = {
      url = "github:aaddrick/claude-desktop-debian";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
  outputs = {
    self,
    nixpkgs,
    home-manager,
    nvf,
    sops-nix,
    ...
  } @ inputs: let
    inherit (self) outputs;
  in {
    # NixOS configuration entrypoint
    # Available through 'nixos-rebuild --flake .#your-hostname'
    nixosConfigurations = {
      # Laptop for home
      alien = nixpkgs.lib.nixosSystem {
        specialArgs = {
          inherit inputs outputs;
        };
        # > Our main nixos configuration file <
        modules = [
          ./systems/alien/configuration.nix
          nvf.nixosModules.default
          sops-nix.nixosModules.sops
        ];
      };
      # NUC server for Jellyfin
      flint = nixpkgs.lib.nixosSystem {
        specialArgs = {
          inherit inputs outputs;
        };
        # > Our main nixos configuration file <
        modules = [
          ./systems/flint/configuration.nix
          nvf.nixosModules.default
          sops-nix.nixosModules.sops
        ];
      };
      # NUC server for skippy
      razorback = nixpkgs.lib.nixosSystem {
        specialArgs = {
          inherit inputs outputs;
        };
        # > Our main nixos configuration file <
        modules = [
          ./systems/razorback/configuration.nix
          nvf.nixosModules.default
          sops-nix.nixosModules.sops
        ];
      };
      # RPi 4 file server at skippy
      behemoth = nixpkgs.lib.nixosSystem {
        specialArgs = {
          inherit inputs outputs;
        };
        # > Our main nixos configuration file <
        modules = [
          nvf.nixosModules.default
          ./systems/behemoth/configuration.nix
          sops-nix.nixosModules.sops
        ];
      };

      # Add this bootstrap configuration
      behemoth-bootstrap = nixpkgs.lib.nixosSystem {
        system = "aarch64-linux";
        specialArgs = {
          inherit inputs outputs;
        };
        modules = [
          "${nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64.nix"
          ./systems/behemoth/bootstrap-configuration.nix
        ];
      };

      # RPi 4 server at skippy - maybe wont use
      bobbie = nixpkgs.lib.nixosSystem {
        specialArgs = {
          inherit inputs outputs;
        };
        # > Our main nixos configuration file <
        modules = [
          nvf.nixosModules.default
          ./systems/bobbie/configuration.nix
        ];
      };
      # RPi 3 server at skippy
      holden = nixpkgs.lib.nixosSystem {
        specialArgs = {
          inherit inputs outputs;
        };
        # > Our main nixos configuration file <
        modules = [./systems/holden/configuration.nix];
      };
      # RPi fleet monitoring host at skippy (gatus + beszel hub)
      tycho = nixpkgs.lib.nixosSystem {
        specialArgs = {
          inherit inputs outputs;
        };
        modules = [
          ./systems/tycho/configuration.nix
          sops-nix.nixosModules.sops
        ];
      };
      # First-boot image for tycho (see systems/tycho/bootstrap-configuration.nix)
      tycho-bootstrap = nixpkgs.lib.nixosSystem {
        system = "aarch64-linux";
        specialArgs = {
          inherit inputs outputs;
        };
        modules = [
          "${nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64.nix"
          ./systems/tycho/bootstrap-configuration.nix
        ];
      };

      # HP Z400 workstation at skippy  (main pc)
      medina = nixpkgs.lib.nixosSystem {
        specialArgs = {
          inherit inputs outputs;
        };
        # > Our main nixos configuration file <
        modules = [
          sops-nix.nixosModules.sops
          nvf.nixosModules.default
          ./systems/medina/configuration.nix
        ];
      };
    };

    # Standalone home-manager configuration entrypoint
    # Available through 'home-manager --flake .#your-username@your-hostname'
    homeConfigurations = {
      "matt@alien" = home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.x86_64-linux; # Home-manager requires 'pkgs' instance
        extraSpecialArgs = {
          inherit inputs outputs;
        };
        # > Our main home-manager configuration file <

        modules = [
          ./home/matt/alien.nix
          nvf.homeManagerModules.default
        ];
      };
      "matt@flint" = home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.x86_64-linux; # Home-manager requires 'pkgs' instance
        extraSpecialArgs = {
          inherit inputs outputs;
        };
        # > Our main home-manager configuration file <
        modules = [
          nvf.homeManagerModules.default
          ./home/matt/flint.nix
        ];
      };
      "matt@razorback" = home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.x86_64-linux; # Home-manager requires 'pkgs' instance
        extraSpecialArgs = {
          inherit inputs outputs;
        };
        # > Our main home-manager configuration file <
        modules = [
          nvf.homeManagerModules.default
          ./home/matt/razorback.nix
        ];
      };
      "matt@medina" = home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.x86_64-linux; # Home-manager requires 'pkgs' instance
        extraSpecialArgs = {
          inherit inputs outputs;
        };
        # > Our main home-manager configuration file <
        modules = [
          nvf.homeManagerModules.default
          ./home/matt/medina.nix
        ];
      };
      "matt@behemoth" = home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.aarch64-linux; # Home-manager requires 'pkgs' instance
        extraSpecialArgs = {
          inherit inputs outputs;
        };
        # > Our main home-manager configuration file <
        modules = [
          nvf.homeManagerModules.default
          ./home/matt/behemoth.nix
        ];
      };
      "matt@bobbie" = home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.aarch64-linux; # Home-manager requires 'pkgs' instance
        extraSpecialArgs = {
          inherit inputs outputs;
        };
        # > Our main home-manager configuration file <
        modules = [
          ./home/matt/bobbie.nix
          nvf.homeManagerModules.default
        ];
      };
      "matt@holden" = home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.aarch64-linux; # Home-manager requires 'pkgs' instance
        extraSpecialArgs = {
          inherit inputs outputs;
        };
        # > Our main home-manager configuration file <
        modules = [./home/matt/holden.nix];
      };
      "matt@tycho" = home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.aarch64-linux; # Home-manager requires 'pkgs' instance
        extraSpecialArgs = {
          inherit inputs outputs;
        };
        # > Our main home-manager configuration file <
        modules = [
          nvf.homeManagerModules.default
          ./home/matt/tycho.nix
        ];
      };
    };
  };
}
