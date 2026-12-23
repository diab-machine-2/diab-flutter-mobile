package com.vbhc.diab;

import android.bluetooth.BluetoothDevice;

/**
 * Created by isens on 2015. 10. 13..
 */
public class ExtendedDevice {
    public BluetoothDevice device;
    public int rssi;
    public boolean isBonded;
    /** Null until an advertisement (or the system cache) gives it. */
    public String name;

    public ExtendedDevice(BluetoothDevice device, int rssi, boolean isBonded, String name) {
        this.device = device;
        this.rssi = rssi;
        this.isBonded = isBonded;
        this.name = name;
    }

    @Override
    public boolean equals(Object o) {
        if (o instanceof ExtendedDevice) {
            final ExtendedDevice that = (ExtendedDevice) o;
            return device.getAddress().equals(that.device.getAddress());
        }
        return super.equals(o);
    }


    public static class AddressComparator {
        public String address;

        @Override
        public boolean equals(Object o) {
            if (o instanceof ExtendedDevice) {
                final ExtendedDevice that = (ExtendedDevice) o;
                return address.equals(that.device.getAddress());
            }
            return super.equals(o);
        }
    }
}
