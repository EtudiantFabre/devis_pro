import 'dart:io';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

class TranscriptionService {
  final SpeechToText _speechToText = SpeechToText();
  bool _speechEnabled = false;
  String _transcribedText = '';
  final AudioPlayer _player = AudioPlayer();
  
  // Initialize speech recognition
  Future<bool> initialize() async {
    if (_speechEnabled) return true;
    
    try {
      _speechEnabled = await _speechToText.initialize(
        onStatus: _onSpeechStatus,
        onError: _onSpeechError,
      );
      return _speechEnabled;
    } catch (e) {
      debugPrint('Error initializing speech recognition: $e');
      return false;
    }
  }
  
  // Status listener for speech recognition
  void _onSpeechStatus(String status) {
    debugPrint('Speech recognition status: $status');
  }
  
  // Error listener for speech recognition
  void _onSpeechError(SpeechRecognitionError error) {
    debugPrint('Speech recognition error: ${error.errorMsg}');
  }
  
  // Result listener for speech recognition
  void _onSpeechResult(SpeechRecognitionResult result) {
    _transcribedText = result.recognizedWords;
    debugPrint('Recognized words: $_transcribedText');
  }
  
  // Transcribe audio file by playing it and listening to it
  Future<String> transcribeAudioFile(File audioFile) async {
    try {
      // Initialize speech recognition
      final bool initialized = await initialize();
      if (!initialized) {
        throw Exception('Speech recognition not available');
      }
      
      // Reset transcribed text
      _transcribedText = '';
      
      // Set up audio player
      await _player.setFilePath(audioFile.path);
      
      // Create a completer to wait for the transcription
      final completer = Completer<String>();
      
      // Start listening before playing audio
      await _speechToText.listen(
        onResult: _onSpeechResult,
        listenFor: Duration(seconds: 60), // Adjust based on your audio length
        localeId: 'fr_FR', // Set to French
        cancelOnError: false,
        partialResults: true,
      );
      
      // Play the audio file
      await _player.play();
      
      // When audio playback completes, stop listening and return the transcription
      _player.playerStateStream.listen((state) async {
        if (state.processingState == ProcessingState.completed) {
          await _player.stop();
          
          // Wait a bit to ensure all speech is captured
          await Future.delayed(Duration(seconds: 2));
          
          // Stop listening
          await _speechToText.stop();
          
          // Complete with the transcribed text
          if (!completer.isCompleted) {
            completer.complete(_transcribedText);
          }
        }
      });
      
      // Set a timeout in case something goes wrong
      Future.delayed(Duration(minutes: 2), () {
        if (!completer.isCompleted) {
          _speechToText.stop();
          completer.complete(_transcribedText.isNotEmpty 
              ? _transcribedText 
              : 'Transcription timeout');
        }
      });
      
      return await completer.future;
    } catch (e) {
      debugPrint('Error transcribing audio: $e');
      return 'Error transcribing audio: $e';
    } finally {
      // Ensure resources are cleaned up
      await _player.stop();
      await _speechToText.stop();
    }
  }
  
  // Alternative method for live transcription
  Future<String> startLiveTranscription({
    required Function(String) onTextUpdate,
    required VoidCallback onComplete,
  }) async {
    try {
      // Initialize speech recognition
      final bool initialized = await initialize();
      if (!initialized) {
        throw Exception('Speech recognition not available');
      }
      
      // Reset transcribed text
      _transcribedText = '';
      
      // Start listening
      await _speechToText.listen(
        onResult: (result) {
          _transcribedText = result.recognizedWords;
          onTextUpdate(_transcribedText);
        },
        listenFor: Duration(minutes: 2),
        localeId: 'fr_FR',
        cancelOnError: false,
        partialResults: true,
      );
      
      return 'Transcription started';
    } catch (e) {
      debugPrint('Error starting live transcription: $e');
      return 'Error starting live transcription: $e';
    }
  }
  
  // Stop live transcription
  Future<String> stopLiveTranscription() async {
    await _speechToText.stop();
    return _transcribedText;
  }
  
  // Check if speech recognition is available
  Future<bool> isSpeechAvailable() async {
    return await initialize();
  }
  
  // Get available locales for speech recognition
  Future<List<LocaleName>> getAvailableLocales() async {
    await initialize();
    return _speechToText.locales();
  }
  
  // Dispose resources
  void dispose() {
    _speechToText.stop();
    _player.dispose();
  }
}

// You can add this class to your audio_recording_screen.dart to use the transcription service
class TranscriptionButton extends StatefulWidget {
  final File audioFile;
  final Function(String) onTranscriptionComplete;
  
  const TranscriptionButton({
    Key? key,
    required this.audioFile,
    required this.onTranscriptionComplete,
  }) : super(key: key);
  
  @override
  _TranscriptionButtonState createState() => _TranscriptionButtonState();
}

class _TranscriptionButtonState extends State<TranscriptionButton> {
  final TranscriptionService _transcriptionService = TranscriptionService();
  bool _isTranscribing = false;
  
  @override
  void dispose() {
    _transcriptionService.dispose();
    super.dispose();
  }
  
  Future<void> _startTranscription() async {
    setState(() {
      _isTranscribing = true;
    });
    
    final String transcription = await _transcriptionService.transcribeAudioFile(widget.audioFile);
    
    setState(() {
      _isTranscribing = false;
    });
    
    widget.onTranscriptionComplete(transcription);
  }
  
  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: _isTranscribing ? null : _startTranscription,
      icon: _isTranscribing 
          ? SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(Icons.mic),
      label: Text(_isTranscribing ? 'Transcription en cours...' : 'Transcrire l\'audio'),
    );
  }
}
