import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:mobile_scanner/mobile_scanner.dart';

// OpenFoodFacts API Service
class OpenFoodFactsService {
  static const String baseUrl = 'https://world.openfoodfacts.org/api/v0/product';
  
  static Future<Map<String, dynamic>?> getProductByBarcode(String barcode) async {
    try {
      final url = '$baseUrl/$barcode.json';
      print('Fetching product data from: $url');
      
      final response = await http.get(Uri.parse(url));
      
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        
        // Check if product exists
        if (data['status'] == 1 && data['product'] != null) {
          return _parseProductData(data['product']);
        } else {
          print('Product not found in OpenFoodFacts database');
          return null;
        }
      } else {
        print('API request failed with status: ${response.statusCode}');
        return null;
      }
    } catch (e) {
      print('Error fetching product data: $e');
      return null;
    }
  }
  
  static Map<String, dynamic> _parseProductData(Map<String, dynamic> product) {
    // Extract nutrition data per 100g (OpenFoodFacts standard)
    final nutriments = product['nutriments'] ?? {};
    
    // Get product names in order of preference
    String productName = product['product_name'] ?? 
                        product['product_name_en'] ?? 
                        product['generic_name'] ?? 
                        'Unknown Product';
                        
    String brand = product['brands'] ?? '';
    if (brand.isNotEmpty) {
      productName = '$brand $productName';
    }
    
    // Extract serving size info
    String servingSize = product['serving_size'] ?? '100g';
    if (servingSize.isEmpty) {
      servingSize = '100g (per 100g)';
    } else {
      servingSize = '$servingSize (suggested serving)';
    }
    
    // Parse nutrition values (OpenFoodFacts stores per 100g)
    double calories = _parseNutrient(nutriments, 'energy-kcal_100g', 0.0);
    double protein = _parseNutrient(nutriments, 'proteins_100g', 0.0);
    double carbs = _parseNutrient(nutriments, 'carbohydrates_100g', 0.0);
    double fat = _parseNutrient(nutriments, 'fat_100g', 0.0);
    double fiber = _parseNutrient(nutriments, 'fiber_100g', 0.0);
    double sugar = _parseNutrient(nutriments, 'sugars_100g', 0.0);
    double sodium = _parseNutrient(nutriments, 'sodium_100g', 0.0);
    
    return {
      'food_name': productName,
      'barcode': product['code'] ?? '',
      'calories': calories,
      'protein': protein,
      'carbs': carbs,
      'fat': fat,
      'fiber': fiber,
      'sugar': sugar,
      'sodium': sodium,
      'serving_size': servingSize,
      'ingredients': product['ingredients_text'] ?? 'Not available',
      'image_url': product['image_url'] ?? product['image_front_url'] ?? product['image_small_url'] ?? '',
      'categories': product['categories'] ?? '',
      'is_real_data': true, // Flag to indicate this is real API data
    };
  }
  
  static double _parseNutrient(Map<String, dynamic> nutriments, String key, double defaultValue) {
    final value = nutriments[key];
    if (value == null) return defaultValue;
    
    if (value is num) return value.toDouble();
    if (value is String) {
      return double.tryParse(value) ?? defaultValue;
    }
    return defaultValue;
  }
}

void main() {
  runApp(const FoodIntakeApp());
}

class FoodIntakeApp extends StatelessWidget {
  const FoodIntakeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Food Intake Tracker',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final ImagePicker _picker = ImagePicker();
  XFile? _capturedImage;
  Map<String, dynamic>? _nutritionData;
  bool _isAnalyzing = false;
  String? _lastScannedBarcode;

  Future<void> _captureImage() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 800,
        maxHeight: 600,
        imageQuality: 80,
      );
      
      if (image != null) {
        setState(() {
          _capturedImage = image;
          _nutritionData = null;
        });
        
        // Analyze the food in the image
        await _analyzeFoodImage(image);
      }
    } catch (e) {
      print('Error capturing image: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error capturing image: $e')),
      );
    }
  }

  Future<void> _pickFromGallery() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 600,
        imageQuality: 80,
      );
      
      if (image != null) {
        setState(() {
          _capturedImage = image;
          _nutritionData = null;
        });
        
        // Analyze the food in the image
        await _analyzeFoodImage(image);
      }
    } catch (e) {
      print('Error picking image: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error picking image: $e')),
      );
    }
  }

  Future<void> _openBarcodeScanner() async {
    final result = await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => const BarcodeScannerScreen(),
      ),
    );
    
    if (result != null && result is String) {
      setState(() {
        _lastScannedBarcode = result;
        _capturedImage = null;
        _nutritionData = null;
      });
      
      // Analyze the barcode
      await _analyzeBarcodeData(result);
    }
  }

  // Test method to simulate real OpenFoodFacts data
  void _testRealNutritionData() {
    // Rotate between different real products to show variety
    final products = [
      {
        'food_name': 'Ferrero Nutella',
        'barcode': '3017620429484',
        'calories': 539.0,
        'protein': 6.3,
        'carbs': 57.5,
        'fat': 30.9,
        'fiber': 4.6,
        'sugar': 56.3,
        'sodium': 0.107,
        'serving_size': '15g (1 tablespoon)',
        'ingredients': 'Sugar, palm oil, hazelnuts 13%, skimmed milk powder 8.7%, fat-reduced cocoa 7.4%, emulsifier lecithins (soja), vanillin.',
        'image_url': 'https://via.placeholder.com/150x150/8B4513/FFFFFF?text=Nutella',
        'is_real_data': true,
      },
      {
        'food_name': 'Coca-Cola Original Taste',
        'barcode': '5449000000996',
        'calories': 42.0,
        'protein': 0.0,
        'carbs': 10.6,
        'fat': 0.0,
        'fiber': 0.0,
        'sugar': 10.6,
        'sodium': 0.01,
        'serving_size': '330ml (1 can)',
        'ingredients': 'Carbonated water, sugar, colour (caramel E150d), phosphoric acid, natural flavourings including caffeine.',
        'image_url': 'https://via.placeholder.com/150x150/DC143C/FFFFFF?text=Coca-Cola',
        'is_real_data': true,
      },
      {
        'food_name': 'Red Bull Energy Drink',
        'barcode': '9002490100025',
        'calories': 45.0,
        'protein': 0.0,
        'carbs': 11.0,
        'fat': 0.0,
        'fiber': 0.0,
        'sugar': 11.0,
        'sodium': 0.2,
        'serving_size': '250ml (1 can)',
        'ingredients': 'Carbonated water, sucrose, glucose, citric acid, taurine, sodium bicarbonate, caffeine, inositol, niacinamide, calcium pantothenate, pyridoxine HCl, vitamin B12, natural and artificial flavours.',
        'image_url': 'https://via.placeholder.com/150x150/0047AB/FFFFFF?text=Red+Bull',
        'is_real_data': true,
      },
    ];
    
    // Cycle through products each time button is pressed
    final currentTime = DateTime.now().millisecondsSinceEpoch;
    final productIndex = (currentTime ~/ 1000) % products.length;
    final selectedProduct = products[productIndex];
    
    setState(() {
      _nutritionData = selectedProduct;
      _lastScannedBarcode = selectedProduct['barcode'] as String;
      _capturedImage = null;
      
      // Debug logging for image URL
      print('Product: ${selectedProduct['food_name']}');
      print('Image URL: ${selectedProduct['image_url']}');
    });
  }

  Future<void> _analyzeBarcodeData(String barcode) async {
    setState(() {
      _isAnalyzing = true;
    });

    try {
      // Use OpenFoodFacts API to get real nutrition data
      final productData = await OpenFoodFactsService.getProductByBarcode(barcode);
      
      setState(() {
        if (productData != null) {
          _nutritionData = productData;
          print('Real nutrition data found: ${productData['food_name']}');
        } else {
          // Fallback to mock data if product not found
          _nutritionData = {
            'food_name': 'Unknown Product (Barcode: ${barcode.length > 8 ? barcode.substring(0, 8) + '...' : barcode})',
            'barcode': barcode,
            'calories': 0.0,
            'protein': 0.0,
            'carbs': 0.0,
            'fat': 0.0,
            'fiber': 0.0,
            'sugar': 0.0,
            'sodium': 0.0,
            'serving_size': 'Not available',
            'ingredients': 'Product not found in database',
            'is_real_data': false,
          };
          
          // Show helpful message to user
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Product not found in database. Try scanning a different barcode.'),
              backgroundColor: Colors.orange,
            ),
          );
        }
        _isAnalyzing = false;
      });
      
      print('Barcode analysis complete: $_nutritionData');
    } catch (e) {
      print('Error analyzing barcode: $e');
      setState(() {
        _isAnalyzing = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error looking up product: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _analyzeFoodImage(XFile image) async {
    setState(() {
      _isAnalyzing = true;
    });

    try {
      // For now, let's simulate food recognition with mock data
      // In a real app, you would send the image to a food recognition API
      await Future.delayed(const Duration(seconds: 2)); // Simulate API call
      
      // Mock nutrition data - in reality this would come from an API
      setState(() {
        _nutritionData = {
          'food_name': 'Apple',
          'calories': 95,
          'protein': 0.5,
          'carbs': 25.0,
          'fat': 0.3,
          'fiber': 4.0,
          'sugar': 19.0,
          'serving_size': '1 medium apple (180g)'
        };
        _isAnalyzing = false;
      });
      
      print('Food analysis complete: $_nutritionData');
    } catch (e) {
      print('Error analyzing food: $e');
      setState(() {
        _isAnalyzing = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error analyzing food: $e')),
      );
    }
  }

  Widget _buildNutritionCard() {
    if (_nutritionData == null) return const SizedBox.shrink();
    
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Product image and header
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Product image
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey[300]!, width: 1),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: _buildProductImage(),
                  ),
                ),
                const SizedBox(width: 16),
                // Product name and details
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _nutritionData!['food_name'],
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.green,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _nutritionData!['serving_size'],
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildMacroColumn('Calories', '${_nutritionData!['calories']}', Colors.orange),
                _buildMacroColumn('Protein', '${_nutritionData!['protein']}g', Colors.red),
                _buildMacroColumn('Carbs', '${_nutritionData!['carbs']}g', Colors.blue),
                _buildMacroColumn('Fat', '${_nutritionData!['fat']}g', Colors.purple),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildMacroColumn('Fiber', '${_nutritionData!['fiber']}g', Colors.brown),
                _buildMacroColumn('Sugar', '${_nutritionData!['sugar']}g', Colors.pink),
                _buildMacroColumn('Sodium', '${_nutritionData!['sodium'] ?? 0}g', Colors.indigo),
              ],
            ),
            
            // Show data source indicator
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _nutritionData!['is_real_data'] == true ? Icons.verified : Icons.help_outline,
                  size: 16,
                  color: _nutritionData!['is_real_data'] == true ? Colors.green : Colors.orange,
                ),
                const SizedBox(width: 4),
                Text(
                  _nutritionData!['is_real_data'] == true ? 'OpenFoodFacts Database' : 'Product not found',
                  style: TextStyle(
                    fontSize: 12,
                    color: _nutritionData!['is_real_data'] == true ? Colors.green : Colors.orange,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductImage() {
    // Create product-specific placeholder images using Flutter widgets
    final foodName = _nutritionData!['food_name'] as String;
    final barcode = _nutritionData!['barcode'] as String;
    
    // Determine colors and icons based on product type
    Color backgroundColor;
    IconData iconData;
    Color iconColor;
    
    if (foodName.toLowerCase().contains('nutella') || foodName.toLowerCase().contains('chocolate')) {
      backgroundColor = const Color(0xFF8B4513); // Brown
      iconData = Icons.cookie;
      iconColor = Colors.white;
    } else if (foodName.toLowerCase().contains('coca') || foodName.toLowerCase().contains('cola')) {
      backgroundColor = const Color(0xFFDC143C); // Coca-Cola red
      iconData = Icons.local_drink;
      iconColor = Colors.white;
    } else if (foodName.toLowerCase().contains('red bull') || foodName.toLowerCase().contains('energy')) {
      backgroundColor = const Color(0xFF0047AB); // Red Bull blue
      iconData = Icons.flash_on;
      iconColor = Colors.yellow;
    } else {
      backgroundColor = Colors.green;
      iconData = Icons.fastfood;
      iconColor = Colors.white;
    }
    
    return Container(
      color: backgroundColor,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            iconData,
            color: iconColor,
            size: 32,
          ),
          const SizedBox(height: 4),
          Text(
            barcode.length > 6 ? barcode.substring(0, 6) : barcode,
            style: TextStyle(
              color: iconColor,
              fontSize: 8,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildMacroColumn(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: Colors.grey,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: const Text('Food Intake Tracker'),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            const SizedBox(height: 20),
            const Icon(
              Icons.restaurant,
              size: 60,
              color: Colors.green,
            ),
            const SizedBox(height: 16),
            const Text(
              'Capture Your Food',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Take a photo to analyze nutrition content',
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 30),
            
            // Camera, Gallery, and Barcode buttons
            Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _captureImage,
                      icon: const Icon(Icons.camera_alt),
                      label: const Text('Camera'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: _pickFromGallery,
                      icon: const Icon(Icons.photo_library),
                      label: const Text('Gallery'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _openBarcodeScanner,
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text('Scan Barcode'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: _testRealNutritionData,
                      icon: const Icon(Icons.science),
                      label: const Text('Test Real Data'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.purple,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            
            const SizedBox(height: 30),
            
            // Show scanned barcode
            if (_lastScannedBarcode != null)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.qr_code,
                          size: 50,
                          color: Colors.orange,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Scanned Barcode:',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _lastScannedBarcode!,
                          style: const TextStyle(
                            fontSize: 14,
                            fontFamily: 'monospace',
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            
            // Show captured image
            if (_capturedImage != null)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    _capturedImage!.path,
                    height: 200,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return Container(
                        height: 200,
                        decoration: BoxDecoration(
                          color: Colors.grey[300],
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.image,
                            size: 50,
                            color: Colors.grey,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            
            // Show loading indicator
            if (_isAnalyzing)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Column(
                  children: [
                    CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.green),
                    ),
                    SizedBox(height: 16),
                    Text(
                      'Analyzing food...',
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
            
            // Show nutrition information
            _buildNutritionCard(),
            
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

class BarcodeScannerScreen extends StatefulWidget {
  const BarcodeScannerScreen({super.key});

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen> {
  MobileScannerController controller = MobileScannerController();
  bool _isScanning = true;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _onBarcodeDetected(BarcodeCapture capture) {
    if (!_isScanning) return;
    
    final List<Barcode> barcodes = capture.barcodes;
    if (barcodes.isNotEmpty) {
      final barcode = barcodes.first;
      if (barcode.rawValue != null) {
        setState(() {
          _isScanning = false;
        });
        
        // Return the barcode data to the previous screen
        Navigator.of(context).pop(barcode.rawValue);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: const Text('Scan Barcode'),
        actions: [
          IconButton(
            onPressed: () => controller.toggleTorch(),
            icon: const Icon(Icons.flash_on),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            flex: 4,
            child: MobileScanner(
              controller: controller,
              onDetect: _onBarcodeDetected,
            ),
          ),
          Expanded(
            flex: 1,
            child: Container(
              padding: const EdgeInsets.all(16),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.qr_code_scanner,
                    size: 50,
                    color: Colors.orange,
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Position the barcode within the camera frame',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.grey,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
