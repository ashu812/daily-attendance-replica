package com.dailyattendance.staff_book

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Typeface
import android.net.Uri
import android.provider.ContactsContract.CommonDataKinds.Phone
import androidx.core.content.FileProvider
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivityLaunchConfigs
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {
    private val background = Executors.newSingleThreadExecutor()
    private var contactResult: MethodChannel.Result? = null
    private var backupRequest: BackupRequest? = null
    private var photoResult: MethodChannel.Result? = null
    private var trialDemo: TrialDemoPlayer? = null
    private val pilotSession by lazy { PilotSessionVault(applicationContext) }
    private val employeeReportFont by lazy {
        val loader = FlutterInjector.instance().flutterLoader()
        Typeface.createFromAsset(assets, loader.getLookupKeyForAsset("assets/fonts/NotoSans-Regular.ttf"))
    }

    private data class BackupRequest(val result: MethodChannel.Result, val password: String, val data: String?)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        trialDemo = TrialDemoPlayer(applicationContext, flutterEngine.renderer)
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "daily_attendance/legal_document", LegalDocumentViewFactory()
        )
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "daily_attendance/device").setMethodCallHandler(::handle)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        trialDemo?.release()
        trialDemo = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun getBackgroundMode(): FlutterActivityLaunchConfigs.BackgroundMode =
        FlutterActivityLaunchConfigs.BackgroundMode.transparent

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "openTrialDemo" -> checkNotNull(trialDemo).open(result)
                "setTrialDemoPlaying" -> {
                    checkNotNull(trialDemo).setPlaying(
                        requireNotNull(call.argument<Number>("textureId")).toLong(),
                        call.argument<Boolean>("playing") == true
                    )
                    result.success(null)
                }
                "closeTrialDemo" -> {
                    val id = requireNotNull(call.argument<Number>("textureId")).toLong()
                    trialDemo?.close(id)
                    result.success(null)
                }
                "contacts" -> requestContacts(result)
                "readPilotSession" -> result.success(pilotSession.read())
                "savePilotSession" -> {
                    pilotSession.write(requireNotNull(call.argument<String>("session")))
                    result.success(null)
                }
                "clearPilotSession" -> {
                    pilotSession.clear()
                    result.success(null)
                }
                "shareText" -> {
                    val text = Intent(Intent.ACTION_SEND).setType("text/plain")
                        .putExtra(Intent.EXTRA_TEXT, call.argument<String>("text").orEmpty())
                    if (call.argument<Boolean>("whatsapp") == true) {
                        try {
                            startActivity(Intent(text).setPackage("com.whatsapp"))
                        } catch (_: ActivityNotFoundException) {
                            share(text)
                        }
                    } else {
                        share(text)
                    }
                    result.success(null)
                }
                "supportPhotos" -> selectSupportPhotos(result)
                "support" -> {
                    openSupportDraft(call.argument<String>("message").orEmpty(), call.argument<List<String>>("photos").orEmpty())
                    result.success(null)
                }
                "sharePdf" -> makePdf(call, result)
                "exportBackup", "importBackup" -> chooseBackup(call, result)
                else -> result.notImplemented()
            }
        } catch (failure: Exception) {
            result.error("device_action", failure.localizedMessage ?: "This action could not be opened.", null)
        }
    }

    private fun requestContacts(result: MethodChannel.Result) {
        if (checkSelfPermission(Manifest.permission.READ_CONTACTS) == PackageManager.PERMISSION_GRANTED) {
            readContacts(result)
        } else if (contactResult == null) {
            contactResult = result
            requestPermissions(arrayOf(Manifest.permission.READ_CONTACTS), CONTACT_PERMISSION)
        } else {
            result.success(null)
        }
    }

    private fun readContacts(result: MethodChannel.Result) = background.execute {
        try {
            val contacts = mutableListOf<Map<String, String>>()
            val seen = mutableSetOf<String>()
            val projection = arrayOf(Phone.DISPLAY_NAME, Phone.NUMBER)
            contentResolver.query(Phone.CONTENT_URI, projection, null, null, "${Phone.DISPLAY_NAME} COLLATE NOCASE")?.use { cursor ->
                while (cursor.moveToNext()) {
                    val name = cursor.getString(0).orEmpty()
                    val phone = cursor.getString(1).orEmpty()
                    if (phone.isNotBlank() && seen.add("$name|$phone")) contacts.add(mapOf("name" to name, "phone" to phone))
                }
            }
            runOnUiThread { result.success(contacts) }
        } catch (failure: Exception) {
            runOnUiThread { result.error("contacts", "Could not open contacts.", null) }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != CONTACT_PERMISSION) return
        val reply = contactResult ?: return
        contactResult = null
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) readContacts(reply) else reply.success(null)
    }

    private fun share(intent: Intent) {
        startActivity(Intent.createChooser(intent, null))
    }

    @Suppress("DEPRECATION")
    private fun selectSupportPhotos(result: MethodChannel.Result) {
        require(photoResult == null) { "Close the current photo picker first." }
        val picker = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("image/*")
            .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        photoResult = result
        try {
            startActivityForResult(picker, SUPPORT_PHOTOS)
        } catch (failure: Exception) {
            photoResult = null
            throw failure
        }
    }

    private fun openSupportDraft(body: String, attachments: List<String>) {
        val subject = "${getString(R.string.app_name)} support"
        val address = "info@hsrapps.com"
        if (attachments.isEmpty()) {
            val uri = Uri.parse("mailto:$address?subject=${Uri.encode(subject)}&body=${Uri.encode(body)}")
            startActivity(Intent(Intent.ACTION_SENDTO, uri))
            return
        }
        val photos = ArrayList(attachments.take(3).map(Uri::parse).filter { it.scheme == "content" })
        require(photos.isNotEmpty()) { "Select one or more photos." }
        val intent = Intent(Intent.ACTION_SEND_MULTIPLE).setType("image/*")
            .putExtra(Intent.EXTRA_EMAIL, arrayOf(address))
            .putExtra(Intent.EXTRA_SUBJECT, subject)
            .putExtra(Intent.EXTRA_TEXT, body)
            .putParcelableArrayListExtra(Intent.EXTRA_STREAM, photos)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        intent.clipData = ClipData.newUri(contentResolver, "Support photos", photos.first()).apply {
            photos.drop(1).forEach { addItem(ClipData.Item(it)) }
        }
        share(intent)
    }

    private fun makePdf(call: MethodCall, result: MethodChannel.Result) {
        val reports = call.argument<List<Map<String, Any>>>("reports").orEmpty()
        val filename = call.argument<String>("name").orEmpty().replace(Regex("[/\\\\:*?\u0022<>|\\p{Cntrl}]"), "_")
            .take(150).removeSuffix(".pdf").ifBlank { "attendance_report" } + ".pdf"
        require(reports.isNotEmpty()) { "No reports are available." }
        background.execute {
            try {
                val reportRoot = File(cacheDir, "reports").apply { mkdirs() }
                reportRoot.listFiles()?.filter { System.currentTimeMillis() - it.lastModified() > 86_400_000 }
                    ?.forEach { it.deleteRecursively() }
                val reportFolder = File(reportRoot, System.nanoTime().toString()).apply { mkdir() }
                val file = File(reportFolder, filename)
                val employeeReport = reports.singleOrNull()?.takeIf { it["template"] == "employee" }
                if (employeeReport == null) {
                    AttendancePdf.write(reports, file, getString(R.string.app_name))
                } else {
                    EmployeeAttendancePdf.write(employeeReport, file, employeeReportFont)
                }
                val uri = FileProvider.getUriForFile(this, "$packageName.share", file)
                runOnUiThread {
                    try {
                        val intent = Intent(Intent.ACTION_SEND).setType("application/pdf")
                            .putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        intent.clipData = ClipData.newRawUri(filename, uri)
                        share(intent)
                        result.success(null)
                    } catch (failure: Exception) {
                        result.error("share_pdf", "Could not open the PDF share sheet.", null)
                    }
                }
            } catch (failure: Exception) {
                runOnUiThread { result.error("create_pdf", "Could not create the PDF report.", null) }
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun chooseBackup(call: MethodCall, result: MethodChannel.Result) {
        require(backupRequest == null) { "Close the current file picker first." }
        val exporting = call.method == "exportBackup"
        val password = call.argument<String>("password").orEmpty()
        val data = if (exporting) requireNotNull(call.argument<String>("data")) else null
        require(password.length >= 8) { "Enter a backup password with at least 8 characters." }
        val intent = Intent(if (exporting) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(if (exporting) "application/octet-stream" else "*/*")
        if (exporting) intent.putExtra(Intent.EXTRA_TITLE, "${getString(R.string.app_name)} Backup.dab")
        backupRequest = BackupRequest(result, password, data)
        try {
            startActivityForResult(intent, BACKUP_PICKER)
        } catch (failure: Exception) {
            backupRequest = null
            throw failure
        }
    }

    @Deprecated("Uses the Flutter host activity result callback for the Android file picker.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == SUPPORT_PHOTOS) {
            val reply = photoResult ?: return
            photoResult = null
            val photos = if (resultCode == Activity.RESULT_OK) {
                data?.clipData?.let { clip ->
                    (0 until minOf(clip.itemCount, 3)).mapNotNull { clip.getItemAt(it).uri?.toString() }
                } ?: listOfNotNull(data?.data?.toString())
            } else emptyList()
            reply.success(photos)
            return
        }
        if (requestCode != BACKUP_PICKER) return
        val operation = backupRequest ?: return
        backupRequest = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            operation.result.success(if (operation.data != null) false else null)
            return
        }
        background.execute {
            try {
                val output = if (operation.data != null) {
                    val encrypted = BackupCipher.encrypt(operation.data, operation.password)
                    requireNotNull(contentResolver.openOutputStream(uri, "wt")).use { it.write(encrypted) }
                    true
                } else {
                    requireNotNull(contentResolver.openInputStream(uri)).use { input ->
                        BackupCipher.decrypt(BackupCipher.read(input), operation.password)
                    }
                }
                runOnUiThread { operation.result.success(output) }
            } catch (failure: Exception) {
                runOnUiThread {
                    operation.result.error("backup", if (operation.data == null)
                        "Could not open this backup. Check the file and password." else "Could not save the backup.", null)
                }
            }
        }
    }

    override fun onDestroy() {
        background.shutdown()
        super.onDestroy()
    }

    companion object {
        private const val CONTACT_PERMISSION = 3020
        private const val BACKUP_PICKER = 3021
        private const val SUPPORT_PHOTOS = 3022
    }
}
