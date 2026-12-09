# Follow-up for the sleep and UI report

Thank you for testing. The screenshot shows excessive blank space when Wi-Fi connections are paused. Version 1.1.3 changes the panel sizing and appearance; it still needs a build and visual confirmation on your Mac.

To investigate sleep recovery, please provide:

1. The installed Ath10k Connectivity version/build, Ath10kMac version and the output of `sw_vers`.
2. Whether the Wi-Fi switch was on before sleep and remains on after waking. Please run the sleep test with it on; pausing connections intentionally blocks automatic reconnection.
3. Whether networks disappear, the app says the kext was interrupted, or the networks remain visible but connection fails. Please copy the app's Diagnostics text before restarting.

Before sleeping, run:

```sh
ioreg -r -l -w 0 -c Ath10kPCIDevice | \
grep -E 'Ath10kPCIDevice|"Ath10k(DriverVersion|Chip|Power[^" ]*|DMAQuarantine|CERingAllocationSucceeded|CE4Ring[^" ]*|TargetProbeAttempted|FirmwareProfileAvailable|WMIInitSucceeded|WMIRuntime[^" ]*|RuntimeStatus|RxSetup[^" ]*|WMIScan(Status|Succeeded|Failed|Terminal|Generation)|BSSCount|Connection(State|Error|LastDisconnectReason|LastCancelOrigin)|EthernetLinkUp)"' \
> ~/Desktop/ath10k-before-sleep.txt
```

After waking, wait about 30 seconds. If Wi-Fi does not reconnect, run this before restarting or pressing Recover:

```sh
ioreg -r -l -w 0 -c Ath10kPCIDevice | \
grep -E 'Ath10kPCIDevice|"Ath10k(DriverVersion|Chip|Power[^" ]*|DMAQuarantine|CERingAllocationSucceeded|CE4Ring[^" ]*|TargetProbeAttempted|FirmwareProfileAvailable|WMIInitSucceeded|WMIRuntime[^" ]*|RuntimeStatus|RxSetup[^" ]*|WMIScan(Status|Succeeded|Failed|Terminal|Generation)|BSSCount|Connection(State|Error|LastDisconnectReason|LastCancelOrigin)|EthernetLinkUp)"' \
> ~/Desktop/ath10k-after-sleep.txt
```

Please attach both text files and the app diagnostic text. If either file is empty, report that too; the device service may be absent. The filter excludes network names, BSSIDs and IP addresses, but please review all diagnostics before sharing.

One correction to my earlier advice: when 2.4 GHz and 5 GHz use the same SSID and security, they share one saved profile. Raising its priority does not prefer one band. You can select a specific BSSID in the connection details. Faster wake reconnection is a separate investigation; this UI update does not claim to fix it.
