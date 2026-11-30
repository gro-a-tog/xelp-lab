# Before a kernel experiment

Evaluate and build a separate configuration. Confirm its kernel, initrd, GPU config, modules, entry name, and available boot disk space. Keep the known-good kernel and generation in the boot menu. Confirm that the menu is accessible and that the known-good entry has booted successfully. Before approving a first boot, save work and have a recovery boot medium available.

Keep the known-good entry as the default. Manually select the experimental entry for a single boot. If it freezes or fails to display, reboot and select the known-good entry. If there is no working menu, boot the recovery medium and use it to reach the known-good installation. A hard reset can lose pending writes. Save kernel logs from the previous boot only if persistent logging captured them. Verify the driver binding before any test.
