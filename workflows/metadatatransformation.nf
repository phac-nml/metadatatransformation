/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    PRINT PARAMS SUMMARY
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

include { samplesheetToList  } from 'plugin/nf-schema'
include { loadIridaSampleIds } from 'plugin/nf-iridanext'

def logo = NfcoreTemplate.logo(workflow, params.monochrome_logs)
def citation = '\n' + WorkflowMain.citation(workflow) + '\n'

// Print parameter summary log to screen
log.info logo + citation

WorkflowMetadatatransformation.initialise(params, log)

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    CONFIG FILES
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT LOCAL MODULES/SUBWORKFLOWS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

//
// SUBWORKFLOW: Consisting of a mix of local and nf-core/modules
//


/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT NF-CORE MODULES/SUBWORKFLOWS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
include { TRANSFORM_METADATA } from '../modules/local/transform/main'
include { WRITE_METADATA     } from '../modules/local/write/main'

//
// MODULE: Installed directly from nf-core/modules
//
include { CUSTOM_DUMPSOFTWAREVERSIONS } from '../modules/nf-core/custom/dumpsoftwareversions/main'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    RUN MAIN WORKFLOW
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow METADATATRANSFORMATION {
    SAMPLE_HEADER = "sample"
    SAMPLE_NAME_HEADER = "sample_name"
    ch_versions = Channel.empty()
    METADATA_ROW_COUNT = 16

    // Track processed IDs
    def processedIDs = [] as Set

    // Create a new channel of metadata from a sample sheet
    input = Channel.fromList(samplesheetToList(params.input, "assets/schema_input.json"))

    // Cast all the metadata to strings:
    // This is to fix a bug with loading CSV sample sheets with nf-schema.
    // Must be done before ID replacement below.
    input = input.map { row ->

        // This prevents empty metadata from being converted to the "[]" string,
        // which causes problems when correcting IDs below.
        convert_to_string = ["irida_id", "id"] + (1..METADATA_ROW_COUNT).collect() { n ->
            return "metadata_${n}"
        }

        // for each key:
        //   if key is one to convert:
        //     if value for key exists (not null):
        //       convert to string
        //     else (null):
        //       convert to empty string ("")
        //   else:
        //     leave unchanged
        def meta = row[0]
        meta = meta.collectEntries([:]){ key, value ->
            convert_to_string.contains(key) ? (meta[key] ? [key, value.toString()] : [key, ""]) : [key, value]
        }

        tuple(meta)
    }

    input = input.map {
        def meta = it[0]

        if (!meta.id || meta.id.toString() == "") {
            meta.id = meta.irida_id
        }

        // Non-alphanumeric characters (excluding _,-,.) will be replaced with "_"
        meta.id = meta.id.replaceAll(/[^A-Za-z0-9_.\-]/, '_')

        // Ensure ID is unique by appending meta.irida_id if needed
        while (processedIDs.contains(meta.id)) {
            meta.id = "${meta.id}_${meta.irida_id}"
        }
        // Add the ID to the set of processed IDs
        processedIDs << meta.id

        tuple(meta)
    }.loadIridaSampleIds()

    metadata_headers = Channel.of(
        tuple(
            SAMPLE_HEADER, SAMPLE_NAME_HEADER,
            params.metadata_1_header, params.metadata_2_header,
            params.metadata_3_header, params.metadata_4_header,
            params.metadata_5_header, params.metadata_6_header,
            params.metadata_7_header, params.metadata_8_header,
            params.metadata_9_header, params.metadata_10_header,
            params.metadata_11_header, params.metadata_12_header,
            params.metadata_13_header, params.metadata_14_header,
            params.metadata_15_header, params.metadata_16_header)
        )

    metadata_rows = input.map{
        def meta = it[0]
        tuple(meta.irida_id, meta.id,
        meta.metadata_1, meta.metadata_2, meta.metadata_3, meta.metadata_4,
        meta.metadata_5, meta.metadata_6, meta.metadata_7, meta.metadata_8,
        meta.metadata_9, meta.metadata_10, meta.metadata_11, meta.metadata_12,
        meta.metadata_13, meta.metadata_14, meta.metadata_15, meta.metadata_16)
    }.toList()

    // TRANSFORM METADATA
    valid_transformations = ['lock', 'age', 'age_pnc', 'earliest', 'populate', 'categorize', 'pnc']

    if(valid_transformations.contains(params.transformation)) {
        write_metadata = WRITE_METADATA (metadata_headers, metadata_rows)
        TRANSFORM_METADATA (write_metadata.results, params.transformation)
    }
    else if (params.transformation == null) {
        exit 1, "Unspecified transformation '--transformation'. Exiting now."
    }
    else {
        exit 1, "Unrecognized transformation '--transformation ${params.transformation}'. Exiting now."
    }

    CUSTOM_DUMPSOFTWAREVERSIONS (
        ch_versions.unique().collectFile(name: 'collated_versions.yml')
    )
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    COMPLETION EMAIL AND SUMMARY
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow.onComplete {
    if (params.email || params.email_on_fail) {
        NfcoreTemplate.email(workflow, params, summary_params, projectDir, log)
    }
    NfcoreTemplate.dump_parameters(workflow, params)
    NfcoreTemplate.summary(workflow, params, log)
    if (params.hook_url) {
        NfcoreTemplate.IM_notification(workflow, params, summary_params, projectDir, log)
    }
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    THE END
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
