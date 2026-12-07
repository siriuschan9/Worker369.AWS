function Update-CloudWatchMetricCache
{
    [Alias('cw_metric_cache_update')]
    [CmdletBinding()]

    $_cmdlet_name = $PSCmdlet.MyInvocation.MyCommand.Name

    try {
        $global:CloudWatchMetricCache = Get-CWMetricList -Verbose:$false
    }
    catch {
        # Remove caught exception emitted into $Error list.
        Pop-ErrorRecord $_

        # Re-throw caught exception.
        $PSCmdlet.ThrowTerminatingError($_)
    }
}