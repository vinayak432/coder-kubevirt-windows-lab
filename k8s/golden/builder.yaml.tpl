# Rendered by scripts/04-golden-builder.sh (substitutes __ISO_URL__).
# 1) win2022-iso   : installer ISO imported by CDI
# 2) win2022-golden: blank 80Gi disk. After install + sysprep it BECOMES the golden image.
apiVersion: cdi.kubevirt.io/v1beta1
kind: DataVolume
metadata:
  name: win2022-iso
  namespace: coder-workspaces
  annotations:
    cdi.kubevirt.io/storage.bind.immediate.requested: "true"
spec:
  source:
    http:
      url: "__ISO_URL__"
  storage:
    accessModes: ["ReadWriteOnce"]
    storageClassName: gp3
    resources:
      requests:
        storage: 8Gi
---
apiVersion: cdi.kubevirt.io/v1beta1
kind: DataVolume
metadata:
  name: win2022-golden
  namespace: coder-workspaces
  annotations:
    cdi.kubevirt.io/storage.bind.immediate.requested: "true"
spec:
  source:
    blank: {}
  storage:
    accessModes: ["ReadWriteOnce"]
    storageClassName: gp3
    resources:
      requests:
        storage: 80Gi
---
apiVersion: kubevirt.io/v1
kind: VirtualMachine
metadata:
  name: win-golden-builder
  namespace: coder-workspaces
spec:
  runStrategy: Halted
  template:
    metadata:
      labels:
        kubevirt.io/domain: win-golden-builder
    spec:
      nodeSelector:
        workload: kvm
      terminationGracePeriodSeconds: 60
      domain:
        cpu:
          cores: 4
        memory:
          guest: 8Gi
        features:
          acpi: {}
          apic: {}
          hyperv:
            relaxed: {}
            vapic: {}
            spinlocks:
              spinlocks: 8191
        clock:
          utc: {}
          timer:
            hpet:
              present: false
            pit:
              tickPolicy: delay
            rtc:
              tickPolicy: catchup
            hyperv: {}
        devices:
          disks:
            - name: installiso
              bootOrder: 1
              cdrom:
                bus: sata
            - name: rootdisk
              bootOrder: 2
              disk:
                bus: sata
            - name: virtio-drivers
              cdrom:
                bus: sata
          interfaces:
            - name: default
              model: e1000e
              masquerade: {}
          inputs:
            - name: tablet
              type: tablet
              bus: usb
      networks:
        - name: default
          pod: {}
      volumes:
        - name: installiso
          persistentVolumeClaim:
            claimName: win2022-iso
        - name: rootdisk
          persistentVolumeClaim:
            claimName: win2022-golden
        - name: virtio-drivers
          containerDisk:
            image: quay.io/kubevirt/virtio-container-disk
