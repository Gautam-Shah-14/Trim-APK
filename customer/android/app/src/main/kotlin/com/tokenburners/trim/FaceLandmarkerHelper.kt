package com.tokenburners.trim

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarker

class FaceLandmarkerHelper(context: Context) {

    private val landmarker: FaceLandmarker

    init {
        val baseOptions = BaseOptions.builder()
            .setModelAssetPath("face_landmarker.task")
            .build()
        val options = FaceLandmarker.FaceLandmarkerOptions.builder()
            .setBaseOptions(baseOptions)
            .setNumFaces(2)
            .setMinFaceDetectionConfidence(0.5f)
            .setMinFacePresenceConfidence(0.5f)
            .setMinTrackingConfidence(0.5f)
            .setRunningMode(com.google.mediapipe.tasks.vision.core.RunningMode.IMAGE)
            .build()
        landmarker = FaceLandmarker.createFromOptions(context, options)
    }

    fun detect(imagePath: String): Map<String, Any> {
        return detectBitmap(BitmapFactory.decodeFile(imagePath))
    }

    fun detectFromBytes(jpegBytes: ByteArray): Map<String, Any> {
        return detectBitmap(BitmapFactory.decodeByteArray(jpegBytes, 0, jpegBytes.size))
    }

    private fun detectBitmap(bitmap: Bitmap?): Map<String, Any> {
        if (bitmap == null) return mapOf("faceCount" to 0, "width" to 0, "height" to 0)

        val mpImage = BitmapImageBuilder(bitmap).build()
        val result = landmarker.detect(mpImage)

        val faceCount = result.faceLandmarks().size
        val width = bitmap.width
        val height = bitmap.height

        if (faceCount == 0) {
            return mapOf("faceCount" to 0, "width" to width, "height" to height)
        }

        // Return only the first face's landmarks as a flat [x0,y0,z0, x1,y1,z1, ...] list.
        // MediaPipe normalises to 0..1; we denormalise to pixel coords for the Dart side.
        val face = result.faceLandmarks()[0]
        val coords = FloatArray(face.size * 3)
        for (i in face.indices) {
            coords[i * 3] = face[i].x() * width
            coords[i * 3 + 1] = face[i].y() * height
            coords[i * 3 + 2] = face[i].z() * width
        }

        return mapOf(
            "faceCount" to faceCount,
            "width" to width,
            "height" to height,
            "landmarks" to coords.toList()
        )
    }

    fun close() {
        landmarker.close()
    }
}
