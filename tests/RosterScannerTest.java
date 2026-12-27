package org.novalottery.scan;

import java.awt.image.BufferedImage;
import java.io.File;
import java.util.Arrays;
import javax.imageio.ImageIO;

/** Exercise the production NV21 decoder on a desktop-generated QR, without a camera. */
public final class RosterScannerTest {
    public static void main(String[] args) throws Exception {
        BufferedImage code = ImageIO.read(new File(args[0]));
        int side = code.getWidth();
        int width = side * 2, height = side + 24;
        byte[] frame = new byte[width * height * 3 / 2];
        Arrays.fill(frame, (byte) 220);
        if (!RosterScanner.decode(frame, width, height).isEmpty() ||
                !RosterScanner.decode(new byte[10], width, height).isEmpty()) {
            throw new AssertionError("Blank or incomplete frame was recognized");
        }
        for (int rotation = 0; rotation < 4; rotation++) {
            for (int y = 0; y < side; y++) {
                for (int x = 0; x < side; x++) {
                    int a = rotation % 2 == 0 ? x : y;
                    int b = rotation % 2 == 0 ? y : x;
                    int pixel = code.getRGB(rotation >= 2 ? side - 1 - a : a,
                            rotation == 1 || rotation == 2 ? side - 1 - b : b);
                    frame[(y + 12) * width + x + side / 2] = (byte) (pixel & 255);
                }
            }
            if (!"http://127.0.0.1:21943/#QmFzZTY0dGVz".equals(RosterScanner.decode(frame, width, height))) {
                throw new AssertionError("Unable to decode NOVA QR at " + rotation * 90 + " degrees");
            }
        }
    }
}
