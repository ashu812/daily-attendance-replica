package com.dailyattendance.staff_book

import android.content.Context
import android.content.res.AssetFileDescriptor
import android.media.MediaPlayer
import io.flutter.FlutterInjector
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry

internal class TrialDemoPlayer(
    private val context: Context,
    private val textures: TextureRegistry
) {
    private val players = mutableMapOf<Long, Playback>()

    fun open(result: MethodChannel.Result) {
        val texture = textures.createSurfaceProducer()
        val id = texture.id()
        val playback = Playback(texture, result) { close(id) }
        players[id] = playback
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            val path = loader.getLookupKeyForAsset("assets/trial/demo.mp4")
            context.assets.openFd(path).use { playback.prepare(it) }
        } catch (_: Exception) {
            close(id)
        }
    }

    fun setPlaying(id: Long, playing: Boolean) {
        val playback = checkNotNull(players[id]) { "Demo playback is unavailable." }
        playback.setPlaying(playing)
    }

    fun close(id: Long) {
        players.remove(id)?.release()
    }

    fun release() {
        players.keys.toList().forEach(::close)
    }

    private class Playback(
        private val texture: TextureRegistry.SurfaceProducer,
        private var ready: MethodChannel.Result?,
        private val onFailure: () -> Unit
    ) : TextureRegistry.SurfaceProducer.Callback {
        private val player = MediaPlayer()
        private var hasSurface = false
        private var wantsPlayback = false

        fun prepare(asset: AssetFileDescriptor) {
            player.setOnErrorListener { _, _, _ ->
                onFailure()
                true
            }
            player.setOnPreparedListener {
                try {
                    texture.setSize(player.videoWidth, player.videoHeight)
                    texture.setCallback(this)
                    onSurfaceAvailable()
                    player.isLooping = true
                    player.setVolume(0f, 0f)
                    ready?.success(texture.id())
                    ready = null
                } catch (_: Exception) {
                    onFailure()
                }
            }
            player.setDataSource(asset.fileDescriptor, asset.startOffset, asset.length)
            player.prepareAsync()
        }

        override fun onSurfaceAvailable() {
            player.setSurface(texture.surface)
            hasSurface = true
            updatePlayback()
        }

        override fun onSurfaceCleanup() {
            hasSurface = false
            updatePlayback()
            player.setSurface(null)
        }

        fun setPlaying(playing: Boolean) {
            wantsPlayback = playing
            updatePlayback()
        }

        private fun updatePlayback() {
            val play = wantsPlayback && hasSurface
            if (play == player.isPlaying) return
            if (play) player.start() else player.pause()
        }

        fun release() {
            texture.setCallback(null)
            player.release()
            texture.release()
            ready?.error("demo_unavailable", "Demo playback is unavailable.", null)
            ready = null
        }
    }
}
