import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:esc_pos_utils/esc_pos_utils.dart';
import 'package:intl/intl.dart';
import 'dart:typed_data';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:image/image.dart' as img;

void main() {
  runApp(const ThermalPrinterApp());
}

class ThermalPrinterApp extends StatelessWidget {
  const ThermalPrinterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Barigan PR 802BL Printer',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
      ),
      home: const ThermalPrinterHome(),
    );
  }
}

class ThermalPrinterHome extends StatefulWidget {
  const ThermalPrinterHome({super.key});

  @override
  State<ThermalPrinterHome> createState() => _ThermalPrinterHomeState();
}

class _ThermalPrinterHomeState extends State<ThermalPrinterHome> {
  List<BluetoothDevice> devicesList = [];
  BluetoothDevice? selectedDevice;
  BluetoothCharacteristic? writeCharacteristic;
  bool isConnected = false;
  bool isConnecting = false;
  bool isScanning = false;
  
  final TextEditingController textController = TextEditingController();
  final TextEditingController priceController = TextEditingController();

  @override
  void initState() {
    super.initState();
    checkPermissions();
    initBluetooth();
  }

  @override
  void dispose() {
    selectedDevice?.disconnect();
    textController.dispose();
    priceController.dispose();
    super.dispose();
  }

  Future<void> initBluetooth() async {
    // Check if Bluetooth is supported
    if (await FlutterBluePlus.isSupported == false) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('อุปกรณ์นี้ไม่รองรับ Bluetooth'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // Listen to Bluetooth adapter state
    FlutterBluePlus.adapterState.listen((BluetoothAdapterState state) {
      if (state == BluetoothAdapterState.on) {
        // Bluetooth is on
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('กรุณาเปิด Bluetooth'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    });
  }

  Future<void> checkPermissions() async {
    if (Platform.isAndroid) {
      Map<Permission, PermissionStatus> statuses = await [
        Permission.bluetooth,
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.location,
      ].request();

      bool allGranted = statuses.values.every((status) => status.isGranted);
      
      if (!allGranted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('กรุณาอนุญาต permissions เพื่อใช้งาน Bluetooth'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> scanDevices() async {
    setState(() {
      isScanning = true;
      devicesList.clear();
    });

    try {
      // Start scanning
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 15));
      
      // Listen to scan results
      FlutterBluePlus.scanResults.listen((results) {
        for (ScanResult result in results) {
          if (result.device.platformName.isNotEmpty && 
              !devicesList.any((device) => device.remoteId == result.device.remoteId)) {
            setState(() {
              devicesList.add(result.device);
            });
          }
        }
      });

      await Future.delayed(const Duration(seconds: 15));
      await FlutterBluePlus.stopScan();

      setState(() {
        isScanning = false;
      });

      if (devicesList.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('ไม่พบอุปกรณ์ กรุณาตรวจสอบว่าเครื่องพิมพ์เปิดอยู่และอยู่ในโหมด pairing'),
          ),
        );
      }
    } catch (e) {
      setState(() {
        isScanning = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('เกิดข้อผิดพลาดในการสแกน: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> connectToDevice(BluetoothDevice device) async {
    setState(() {
      isConnecting = true;
    });

    try {
      await device.connect(timeout: const Duration(seconds: 15));
      
      // Discover services
      List<BluetoothService> services = await device.discoverServices();
      
      // Find write characteristic (usually in Serial Port service)
      for (BluetoothService service in services) {
        for (BluetoothCharacteristic characteristic in service.characteristics) {
          if (characteristic.properties.write || characteristic.properties.writeWithoutResponse) {
            writeCharacteristic = characteristic;
            break;
          }
        }
        if (writeCharacteristic != null) break;
      }

      if (writeCharacteristic == null) {
        throw Exception('ไม่พบ write characteristic');
      }
      
      setState(() {
        selectedDevice = device;
        isConnected = true;
        isConnecting = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('เชื่อมต่อกับ ${device.platformName} สำเร็จ'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      setState(() {
        isConnecting = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('ไม่สามารถเชื่อมต่อได้: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> disconnect() async {
    try {
      await selectedDevice?.disconnect();
      setState(() {
        selectedDevice = null;
        writeCharacteristic = null;
        isConnected = false;
      });
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('ตัดการเชื่อมต่อแล้ว'),
          backgroundColor: Colors.orange,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('เกิดข้อผิดพลาดในการตัดการเชื่อมต่อ: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> sendDataToPrinter(List<int> bytes) async {
    if (!isConnected || writeCharacteristic == null) {
      throw Exception('ไม่ได้เชื่อมต่อกับเครื่องพิมพ์');
    }

    try {
      // Split data into chunks (most printers have MTU limitations)
      const int chunkSize = 20;
      for (int i = 0; i < bytes.length; i += chunkSize) {
        int end = (i + chunkSize < bytes.length) ? i + chunkSize : bytes.length;
        List<int> chunk = bytes.sublist(i, end);
        
        await writeCharacteristic!.write(chunk, withoutResponse: false);
        await Future.delayed(const Duration(milliseconds: 50)); // Small delay between chunks
      }
    } catch (e) {
      throw Exception('ไม่สามารถส่งข้อมูลไปยังเครื่องพิมพ์ได้: $e');
    }
  }

  Future<void> openCashDrawer() async {
    if (!isConnected || writeCharacteristic == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('กรุณาเชื่อมต่อเครื่องพิมพ์ก่อน'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      // Try both channels for better compatibility (some drawers use pin 2 or 5)
      // ESC p m t1 t2
      final List<int> kickDrawerChannel0 = [27, 112, 0, 50, 250];
      final List<int> kickDrawerChannel1 = [27, 112, 1, 50, 250];

      await sendDataToPrinter(kickDrawerChannel0);
      await Future.delayed(const Duration(milliseconds: 150));
      await sendDataToPrinter(kickDrawerChannel1);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('เปิดลิ้นชักแล้ว'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('เปิดลิ้นชักไม่สำเร็จ: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> printReceipt() async {
    if (!isConnected || writeCharacteristic == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('กรุณาเชื่อมต่อเครื่องพิมพ์ก่อน'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      final profile = await CapabilityProfile.load();
      final generator = Generator(PaperSize.mm58, profile);
      List<int> bytes = [];

      // Header
      bytes += generator.text('ร้าน ABC Store',
          styles: const PosStyles(
            align: PosAlign.center,
            height: PosTextSize.size2,
            width: PosTextSize.size2,
          ));
      
      bytes += generator.text('123 ถนนสุขุมวิท',
          styles: const PosStyles(align: PosAlign.center));
      
      bytes += generator.text('โทร: 02-123-4567',
          styles: const PosStyles(align: PosAlign.center));
      
      bytes += generator.hr();
      
      // Date and time
      String currentDateTime = DateFormat('dd/MM/yyyy HH:mm:ss').format(DateTime.now());
      bytes += generator.text('วันที่: $currentDateTime',
          styles: const PosStyles(align: PosAlign.left));
      
      bytes += generator.hr();
      
      // Items
      if (textController.text.isNotEmpty) {
        bytes += generator.row([
          PosColumn(text: textController.text, width: 8),
          PosColumn(text: '${priceController.text.isEmpty ? "0" : priceController.text} บาท', 
                   width: 4, styles: const PosStyles(align: PosAlign.right)),
        ]);
      }
      
      bytes += generator.hr();
      
      // Total
      bytes += generator.row([
        PosColumn(text: 'รวมทั้งสิ้น', width: 8, 
                 styles: const PosStyles(height: PosTextSize.size2, width: PosTextSize.size2)),
        PosColumn(text: '${priceController.text.isEmpty ? "0" : priceController.text} บาท', 
                 width: 4, 
                 styles: const PosStyles(
                   align: PosAlign.right,
                   height: PosTextSize.size2,
                   width: PosTextSize.size2
                 )),
      ]);
      
      bytes += generator.hr();
      
      // Footer
      bytes += generator.text('ขอบคุณที่ใช้บริการ',
          styles: const PosStyles(align: PosAlign.center));
      
      bytes += generator.text('โปรดเก็บใบเสร็จไว้เป็นหลักฐาน',
          styles: const PosStyles(align: PosAlign.center));
      
      // Cut paper
      bytes += generator.feed(3);
      bytes += generator.cut();

      // Send to printer
      await sendDataToPrinter(bytes);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('พิมพ์สำเร็จ!'),
          backgroundColor: Colors.green,
        ),
      );

    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('เกิดข้อผิดพลาดในการพิมพ์: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> printTestPage() async {
    if (!isConnected || writeCharacteristic == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('กรุณาเชื่อมต่อเครื่องพิมพ์ก่อน'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      final profile = await CapabilityProfile.load();
      final generator = Generator(PaperSize.mm58, profile);
      List<int> bytes = [];

      bytes += generator.text('Test Print',
          styles: const PosStyles(
            align: PosAlign.center,
            height: PosTextSize.size2,
            width: PosTextSize.size2,
          ));
      
      bytes += generator.text('Barigan PR 802BL',
          styles: const PosStyles(align: PosAlign.center));
      
      bytes += generator.text('Connection: SUCCESS',
          styles: const PosStyles(align: PosAlign.center));
      
      String currentDateTime = DateFormat('dd/MM/yyyy HH:mm:ss').format(DateTime.now());
      bytes += generator.text('Time: $currentDateTime',
          styles: const PosStyles(align: PosAlign.center));
      
      bytes += generator.feed(3);
      bytes += generator.cut();

      // Send to printer
      await sendDataToPrinter(bytes);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('พิมพ์ทดสอบสำเร็จ!'),
          backgroundColor: Colors.green,
        ),
      );

    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('เกิดข้อผิดพลาดในการพิมพ์ทดสอบ: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> printThaiAsImage() async {
    if (!isConnected || writeCharacteristic == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('กรุณาเชื่อมต่อเครื่องพิมพ์ก่อน'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      final profile = await CapabilityProfile.load();
      final generator = Generator(PaperSize.mm58, profile);
      List<int> bytes = [];

      const int paperWidthPx = 384; // 58mm กว้างประมาณ 384px

      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final ui.Canvas canvas = ui.Canvas(recorder);
      final ui.Paint paint = ui.Paint()..color = const ui.Color(0xFFFFFFFF);

      const double height = 220.0;
      // เอา const ออกจาก Rect.fromLTWH และใช้ ui.Rect
      canvas.drawRect(
        ui.Rect.fromLTWH(0, 0, paperWidthPx.toDouble(), height),
        paint,
      );

      final textPainter = TextPainter(
        text: const TextSpan(
          text: 'ทดสอบภาษาไทย (รูปภาพ)\nร้าน บริการดีดี\nสวัสดีครับ ยอดรวม 123.45 บาท',
          style: TextStyle(
            color: Colors.black,
            fontSize: 24,
          ),
        ),
        // ใช้ ui.TextDirection.ltr
        textDirection: ui.TextDirection.ltr,
        textAlign: TextAlign.left,
      );

      textPainter.layout(maxWidth: paperWidthPx.toDouble());
      textPainter.paint(canvas, const Offset(0, 0));

      final ui.Image uiImage = await recorder
          .endRecording()
          .toImage(paperWidthPx, textPainter.height.ceil());

      final ByteData? byteData =
          await uiImage.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (byteData == null) {
        throw Exception('ไม่สามารถแปลงภาพเป็นไบต์ได้');
      }
      final Uint8List rgbaBytes = byteData.buffer.asUint8List();

      // ใช้ signature ของ image 3.x
      final img.Image raster = img.Image.fromBytes(
        uiImage.width,
        uiImage.height,
        rgbaBytes,
        format: img.Format.rgba,
      );

      bytes += generator.imageRaster(raster, align: PosAlign.left);
      bytes += generator.feed(2);
      bytes += generator.cut();

      await sendDataToPrinter(bytes);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('พิมพ์ไทยแบบรูปภาพ สำเร็จ'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('พิมพ์ไทยแบบรูปภาพ ไม่สำเร็จ: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Barigan PR 802BL Printer'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(
            icon: const Icon(Icons.bluetooth),
            onPressed: scanDevices,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Connection Status Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(
                          isConnected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                          color: isConnected ? Colors.green : Colors.red,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isConnected 
                              ? 'เชื่อมต่อกับ: ${selectedDevice?.platformName ?? "Unknown"}'
                              : 'ไม่ได้เชื่อมต่อ',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: isScanning ? null : scanDevices,
                            icon: isScanning 
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.search),
                            label: Text(isScanning ? 'กำลังสแกน...' : 'สแกนอุปกรณ์'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (isConnected)
                          ElevatedButton.icon(
                            onPressed: disconnect,
                            icon: const Icon(Icons.bluetooth_disabled),
                            label: const Text('ตัดการเชื่อมต่อ'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red,
                              foregroundColor: Colors.white,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            
            const SizedBox(height: 16),
            
            // Device List
            if (devicesList.isNotEmpty) ...[
              Text(
                'อุปกรณ์ที่พบ:',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Expanded(
                flex: 1,
                child: ListView.builder(
                  itemCount: devicesList.length,
                  itemBuilder: (context, index) {
                    BluetoothDevice device = devicesList[index];
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.print),
                        title: Text(device.platformName.isNotEmpty ? device.platformName : 'Unknown Device'),
                        subtitle: Text(device.remoteId.toString()),
                        trailing: isConnecting && selectedDevice?.remoteId == device.remoteId
                          ? const CircularProgressIndicator()
                          : ElevatedButton(
                              onPressed: isConnected ? null : () => connectToDevice(device),
                              child: const Text('เชื่อมต่อ'),
                            ),
                      ),
                    );
                  },
                ),
              ),
            ],
            
            const SizedBox(height: 16),
            
            // Print Form
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
            Text(
                      'ข้อมูลสำหรับพิมพ์',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: textController,
                      decoration: const InputDecoration(
                        labelText: 'รายการ/ข้อความ',
                        border: OutlineInputBorder(),
                        hintText: 'กรอกรายการหรือข้อความที่ต้องการพิมพ์',
                      ),
                      maxLines: 2,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: priceController,
                      decoration: const InputDecoration(
                        labelText: 'ราคา (บาท)',
                        border: OutlineInputBorder(),
                        hintText: 'กรอกราคา',
                      ),
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: isConnected ? printTestPage : null,
                            icon: const Icon(Icons.print),
                            label: const Text('พิมพ์ทดสอบ'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.orange,
                              foregroundColor: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: isConnected ? printReceipt : null,
                            icon: const Icon(Icons.receipt),
                            label: const Text('พิมพ์ใบเสร็จ'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green,
                              foregroundColor: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ElevatedButton.icon(
                          onPressed: isConnected ? openCashDrawer : null,
                          icon: const Icon(Icons.point_of_sale),
                          label: const Text('เปิดลิ้นชัก'),
                        ),
                        ElevatedButton.icon(
                          onPressed: isConnected ? printThaiAsImage : null,
                          icon: const Icon(Icons.image),
                          label: const Text('ไทย (รูปภาพ)'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
