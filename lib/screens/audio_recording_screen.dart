import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:just_audio/just_audio.dart';
import '../services/transcription_service.dart';
import '../services/audio_recording_service.dart';
import '../theme/app_theme.dart';
import 'create_quote_screen.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;

class AudioRecordingScreen extends StatefulWidget {
  const AudioRecordingScreen({super.key});

  @override
  State<AudioRecordingScreen> createState() => _AudioRecordingScreenState();
}

class _AudioRecordingScreenState extends State<AudioRecordingScreen> {
  final AudioRecordingService _audioService = AudioRecordingService();
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<PlayerState>? _playerStateSub;

  // Add the Gemini model instance
  // Modifiez cette partie pour utiliser un modèle simple et lister les modèles disponibles
  // Alternative avec le modèle Flash
  final model = GenerativeModel(
    model: 'gemini-2.5-flash-preview-05-20', // Version Flash, plus rapide
    apiKey: 'AIzaSyDo4bsxCs53-fFateT3SLf0CigrYf2kC24',
  );
  
  // Ajoutez cette méthode pour lister les modèles disponibles
  Future<void> _listAvailableModels() async {
    try {
      setState(() {
        _isLoading = true;
      });
      
      // Utiliser l'API HTTP directement pour lister les modèles
      final client = http.Client();
      final url = Uri.parse('https://generativelanguage.googleapis.com/v1beta/models');
      final response = await client.get(
        url,
        headers: {
          'Content-Type': 'application/json',
          'x-goog-api-key': 'AIzaSyDo4bsxCs53-fFateT3SLf0CigrYf2kC24',
        },
      );
      
      if (response.statusCode == 200) {
        final modelsData = jsonDecode(response.body);
        print('Modèles disponibles: $modelsData');
        
        // Afficher les modèles dans une boîte de dialogue
        if (mounted) {
          _showAvailableModelsDialog(modelsData);
        }
      } else {
        print('Erreur lors de la récupération des modèles: ${response.statusCode} - ${response.body}');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Erreur lors de la récupération des modèles: ${response.statusCode}')),
          );
        }
      }
      
      setState(() {
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      print('Exception lors de la récupération des modèles: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Exception lors de la récupération des modèles: $e')),
        );
      }
    }
  }

  // Ajoutez cette méthode pour afficher les modèles disponibles
  Future<void> _showAvailableModelsDialog(Map<String, dynamic> modelsData) async {
    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Modèles Disponibles'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Voici la liste des modèles disponibles:',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey[300]!),
                ),
                child: Text(
                  const JsonEncoder.withIndent('  ').convert(modelsData),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  bool _isRecording = false;
  bool _isLoading = false;
  Duration _recordingDuration = Duration.zero;
  List<AudioFile> _recordings = [];
  String? _currentPlayingPath;
  bool _isPlaying = false;

  @override
  void initState() {
    super.initState();
    _loadRecordings();
    // Ecouteur unique de l'état du lecteur pour gérer la fin de lecture
    _playerStateSub = _player.playerStateStream.listen((state) async {
      if (!mounted) return;
      final bool isPlaying = state.playing;
      final bool isCompleted =
          state.processingState == ProcessingState.completed;
      if (isCompleted) {
        try {
          await _player.stop();
          await _player.seek(Duration.zero);
        } catch (_) {}
        setState(() {
          _isPlaying = false;
          _currentPlayingPath = null;
        });
      } else {
        setState(() {
          _isPlaying = isPlaying;
        });
      }
    });
  }

  @override
  void dispose() {
    _audioService.dispose();
    _player.dispose();
    _playerStateSub?.cancel();
    super.dispose();
  }

  Future<void> _loadRecordings() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final recordings = await _getStoredRecordings();
      setState(() {
        _recordings = recordings;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur lors du chargement: $e')),
        );
      }
    }
  }

  Future<List<AudioFile>> _getStoredRecordings() async {
    final Directory appDir = await getApplicationDocumentsDirectory();
    final Directory audioDir = Directory('${appDir.path}/recordings');

    if (!await audioDir.exists()) {
      await audioDir.create(recursive: true);
      return [];
    }

    final List<FileSystemEntity> files = await audioDir.list().toList();
    final List<AudioFile> recordings = [];

    for (final file in files) {
      if (file is File && file.path.endsWith('.m4a')) {
        final stat = await file.stat();
        recordings.add(AudioFile(
          path: file.path,
          name: file.path.split('/').last,
          dateCreated: stat.modified,
          size: stat.size,
        ));
      }
    }

    recordings.sort((a, b) => b.dateCreated.compareTo(a.dateCreated));
    return recordings;
  }

  Future<void> _startRecording() async {
    try {
      await _audioService.startRecording();
      setState(() {
        _isRecording = true;
        _recordingDuration = Duration.zero;
      });

      _startTimer();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
    }
  }

  Future<void> _stopRecording() async {
    try {
      final file = await _audioService.stopRecording();
      if (file != null) {
        await _saveRecording(file);
        setState(() {
          _isRecording = false;
          _recordingDuration = Duration.zero;
        });
        _loadRecordings();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
    }
  }

  Future<void> _saveRecording(File file) async {
    final Directory appDir = await getApplicationDocumentsDirectory();
    final Directory audioDir = Directory('${appDir.path}/recordings');

    if (!await audioDir.exists()) {
      await audioDir.create(recursive: true);
    }

    final String fileName =
        'recording_${DateTime.now().millisecondsSinceEpoch}.m4a';
    final String newPath = '${audioDir.path}/$fileName';

    await file.copy(newPath);
    await file.delete(); // Supprimer le fichier temporaire
  }

  Future<void> _togglePlay(AudioFile recording) async {
    try {
      if (_currentPlayingPath != recording.path) {
        // Arrêter toute lecture en cours et désactiver la boucle
        await _player.stop();
        await _player.setLoopMode(LoopMode.off);
        await _player.setFilePath(recording.path);
        _currentPlayingPath = recording.path;
        await _player.play();
        setState(() {
          _isPlaying = true;
        });
      } else {
        if (_isPlaying) {
          await _player.pause();
          setState(() {
            _isPlaying = false;
          });
        } else {
          await _player.play();
          setState(() {
            _isPlaying = true;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur de lecture: $e')),
        );
      }
    }
  }

  void _startTimer() {
    Future.delayed(const Duration(seconds: 1), () {
      if (_isRecording && mounted) {
        setState(() {
          _recordingDuration =
              Duration(seconds: _recordingDuration.inSeconds + 1);
        });
        _startTimer();
      }
    });
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    return '$minutes:$seconds';
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _shareRecording(AudioFile recording) async {
    try {
      final file = XFile(recording.path);
      await Share.shareXFiles(
        [file],
        text: 'Enregistrement audio - ${recording.name}',
        subject: 'Enregistrement audio DevisPro',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur lors du partage: $e')),
        );
      }
    }
  }

  Future<void> _deleteRecording(AudioFile recording) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer l\'enregistrement'),
        content: const Text(
            'Êtes-vous sûr de vouloir supprimer cet enregistrement ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.errorColor,
            ),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        final file = File(recording.path);
        await file.delete();
        _loadRecordings();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Enregistrement supprimé')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Erreur lors de la suppression: $e')),
          );
        }
      }
    }
  }

  // In your _processWithAI method, update it to use the new transcription service
  
  Future<void> _processWithAI(AudioFile recording) async {
    try {
      setState(() {
        _isLoading = true;
      });
  
      // Create a transcription service
      final transcriptionService = TranscriptionService();
      
      // Show a dialog to indicate transcription is in progress
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Transcription de l\'audio en cours...')),
        );
      }
      
      // Transcribe the audio file
      final String transcription = await transcriptionService.transcribeAudioFile(
        File(recording.path)
      );
      
      if (transcription.isEmpty || transcription.contains('Error')) {
        throw Exception("La transcription a échoué: $transcription");
      }
      
      // Show a success message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Transcription terminée, génération du devis...')),
        );
      }
  
      // Prepare the prompt for Gemini with the transcription
      final prompt = '''
      Génère un devis préliminaire détaillé basé sur la transcription suivante d'une conversation avec un client:
      
      TRANSCRIPTION:
      $transcription
      
      Crée un devis préliminaire avec la structure suivante:
      - Informations client (nom, coordonnées, adresse)
      - Exigences et portée du projet
      - Liste des services demandés
      - Calendrier estimé
      - Estimation budgétaire approximative
      - Demandes ou conditions spécifiques du client
      
      Formate la réponse de manière claire et structurée pour servir de base à la création d'un devis formel.
      ''';
  
      // Generate content using Gemini
      final content = await model.generateContent([
        Content.text(prompt),
      ]);
  
      final response = content.text;
  
      setState(() {
        _isLoading = false;
      });
  
      if (mounted) {
        // Show the generated pre-quote
        final transcribedText =
            await _showTranscriptionDialog(recording, response!);
  
        if (transcribedText != null && transcribedText.isNotEmpty) {
          // Navigate to quote creation with the pre-quote
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => CreateQuoteScreen(
                initialText: transcribedText,
              ),
            ),
          );
        }
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      if (mounted) {
        print("Error : $e");
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur lors du traitement avec l\'IA: $e')),
        );
      }
    }
  }

  // Méthode pour transcriber l'audio
  Future<String> _transcribeAudio(AudioFile recording) async {
    try {
      // Utilisation de l'API Google Speech-to-Text
      final file = File(recording.path);
      final bytes = await file.readAsBytes();
      final base64Audio = base64Encode(bytes);
      
      // Créer la requête pour l'API Speech-to-Text
      final url = Uri.parse('https://speech.googleapis.com/v1/speech:recognize');
      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'X-Goog-Api-Key': 'AIzaSyDo4bsxCs53-fFateT3SLf0CigrYf2kC24', // Utilisez la même clé API ou une clé spécifique pour Speech
        },
        body: jsonEncode({
          'config': {
            'encoding': 'LINEAR16',
            'sampleRateHertz': 16000,
            'languageCode': 'fr-FR',
            'enableAutomaticPunctuation': true,
            'model': 'default',
          },
          'audio': {
            'content': base64Audio,
          },
        }),
      );
      
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        String transcription = '';
        
        if (data['results'] != null) {
          for (var result in data['results']) {
            if (result['alternatives'] != null && result['alternatives'].isNotEmpty) {
              transcription += result['alternatives'][0]['transcript'] + ' ';
            }
          }
        }
        
        return transcription.trim();
      } else {
        print('Erreur de transcription: ${response.statusCode} - ${response.body}');
        
        // Si la transcription échoue, utilisez une méthode alternative
        return await _transcribeAudioAlternative(recording);
      }
    } catch (e) {
      print('Exception lors de la transcription: $e');
      
      // Si une exception se produit, utilisez une méthode alternative
      return await _transcribeAudioAlternative(recording);
    }
  }
  
  // Méthode alternative de transcription (utilisant un autre service)
  Future<String> _transcribeAudioAlternative(AudioFile recording) async {
    try {
      // Tentative avec l'API AssemblyAI (vous devrez vous inscrire pour obtenir une clé API)
      final file = File(recording.path);
      final bytes = await file.readAsBytes();
      
      // Étape 1: Télécharger le fichier
      final uploadUrl = Uri.parse('https://api.assemblyai.com/v2/upload');
      final uploadResponse = await http.post(
        uploadUrl,
        headers: {
          'Content-Type': 'application/octet-stream',
          'Authorization': 'YOUR_ASSEMBLY_AI_KEY', // Remplacez par votre clé API
        },
        body: bytes,
      );
      
      if (uploadResponse.statusCode == 200) {
        final uploadData = jsonDecode(uploadResponse.body);
        final audioUrl = uploadData['upload_url'];
        
        // Étape 2: Transcription
        final transcribeUrl = Uri.parse('https://api.assemblyai.com/v2/transcript');
        final transcribeResponse = await http.post(
          transcribeUrl,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'YOUR_ASSEMBLY_AI_KEY', // Remplacez par votre clé API
          },
          body: jsonEncode({
            'audio_url': audioUrl,
            'language_code': 'fr',
          }),
        );
        
        if (transcribeResponse.statusCode == 200) {
          final transcribeData = jsonDecode(transcribeResponse.body);
          final transcriptId = transcribeData['id'];
          
          // Étape 3: Attendre et récupérer la transcription
          bool completed = false;
          String transcription = '';
          
          while (!completed) {
            await Future.delayed(const Duration(seconds: 3));
            
            final resultUrl = Uri.parse('https://api.assemblyai.com/v2/transcript/$transcriptId');
            final resultResponse = await http.get(
              resultUrl,
              headers: {
                'Authorization': 'YOUR_ASSEMBLY_AI_KEY', // Remplacez par votre clé API
              },
            );
            
            if (resultResponse.statusCode == 200) {
              final resultData = jsonDecode(resultResponse.body);
              
              if (resultData['status'] == 'completed') {
                completed = true;
                transcription = resultData['text'];
              } else if (resultData['status'] == 'error') {
                completed = true;
                throw Exception('Erreur de transcription: ${resultData['error']}');
              }
            }
          }
          
          return transcription;
        }
      }
      
      // Si tout échoue, retournez un message d'erreur
      return "La transcription a échoué. Veuillez réessayer ou utiliser une autre méthode.";
    } catch (e) {
      print('Exception lors de la transcription alternative: $e');
      return "La transcription a échoué. Veuillez réessayer ou utiliser une autre méthode.";
    }
  }

  Future<String?> _showTranscriptionDialog(
      AudioFile recording, String aiResponse) async {
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Pre-Quote Generated'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Here is the AI-generated pre-quote based on your recording:',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey[300]!),
                ),
                child: Text(
                  aiResponse,
                  style: const TextStyle(fontSize: 14),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, aiResponse),
            child: const Text('Create Quote'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Enregistrement Audio'),
        actions: [
          IconButton(
            icon: const Icon(Icons.list),
            onPressed: _listAvailableModels,
            tooltip: 'Lister les modèles',
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadRecordings,
            tooltip: 'Actualiser',
          ),
        ],
      ),
      body: Column(
        children: [
          // Section d'enregistrement
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppTheme.primaryColor.withOpacity(0.1),
                  AppTheme.primaryColor.withOpacity(0.05),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: Column(
              children: [
                // Bouton d'enregistrement
                GestureDetector(
                  onTap: _isRecording ? _stopRecording : _startRecording,
                  child: Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _isRecording
                          ? AppTheme.errorColor
                          : AppTheme.primaryColor,
                      boxShadow: [
                        BoxShadow(
                          color: (_isRecording
                                  ? AppTheme.errorColor
                                  : AppTheme.primaryColor)
                              .withOpacity(0.3),
                          blurRadius: 20,
                          spreadRadius: 5,
                        ),
                      ],
                    ),
                    child: Icon(
                      _isRecording ? Icons.stop : Icons.mic,
                      size: 48,
                      color: Colors.white,
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Statut et durée
                Text(
                  _isRecording
                      ? 'Enregistrement en cours...'
                      : 'Appuyez pour enregistrer',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),

                if (_isRecording) ...[
                  const SizedBox(height: 8),
                  Text(
                    _formatDuration(_recordingDuration),
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: AppTheme.errorColor,
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ],
              ],
            ),
          ),

          // Liste des enregistrements
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _recordings.isEmpty
                    ? _buildEmptyState()
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _recordings.length,
                        itemBuilder: (context, index) {
                          final recording = _recordings[index];
                          return _buildRecordingCard(recording);
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.mic_off,
              size: 80,
              color: AppTheme.textLight,
            ),
            const SizedBox(height: 16),
            Text(
              'Aucun enregistrement',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Commencez par enregistrer votre première discussion',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecordingCard(AudioFile recording) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: Colors.black.withOpacity(0.1),
          width: 1.0,
        ),
      ),
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.audiotrack,
                    color: AppTheme.primaryColor,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        recording.name,
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        DateFormat('dd/MM/yyyy à HH:mm')
                            .format(recording.dateCreated),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppTheme.textSecondary,
                            ),
                      ),
                    ],
                  ),
                ),
                Text(
                  _formatFileSize(recording.size),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Actions
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _togglePlay(recording),
                    icon: Icon(
                      (_currentPlayingPath == recording.path && _isPlaying)
                          ? Icons.pause
                          : Icons.play_arrow,
                    ),
                    label: const Text(''),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _shareRecording(recording),
                    icon: const Icon(Icons.share),
                    label: const Text(''),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _processWithAI(recording),
                    icon: const Icon(Icons.psychology),
                    label: const Text(''),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => _deleteRecording(recording),
                  icon: const Icon(Icons.delete),
                  color: AppTheme.errorColor,
                  tooltip: 'Supprimer',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class AudioFile {
  final String path;
  final String name;
  final DateTime dateCreated;
  final int size;

  AudioFile({
    required this.path,
    required this.name,
    required this.dateCreated,
    required this.size,
  });
}
