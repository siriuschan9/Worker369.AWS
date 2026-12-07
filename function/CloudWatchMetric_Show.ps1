function Show-CloudWatchMetric
{
    [CmdletBinding()]
    param (
        [Parameter()]
        [switch]
        $RefreshCache,

        [ValidateSet('Namespace', $null)]
        [string]
        $GroupBy = 'Namespace',

        [Int[]]
        $Sort,

        [Int[]]
        $Exclude,

        [scriptblock]
        $Where = {$true},

        [switch]
        $PassThru,

        [switch]
        $PlainText,

        [switch]
        $NoRowSeparator
    )

    # Use snake_case.
    $_refresh_cache    = $RefreshCache.IsPresent
    $_view             = $View
    $_custom_view      = $CustomView
    $_filter           = $Filter
    $_group_by         = $GroupBy
    $_sort             = $Sort
    $_exclude          = $Exclude
    $_where            = $Where
    $_pass_thru        = $PassThru.IsPresent
    $_plain_text       = $PlainText.IsPresent
    $_no_row_separator = $NoRowSeparator.IsPresent

    # For easy pick-up later.
    $_cmdlet_name = $PSCmdlet.MyInvocation.MyCommand.Name

    try {
        if (-not (Get-Variable -Scope Global -ErrorAction SilentlyContinue 'CloudWatchMetricCache')) {
            New-Variable -Scope Global -Name 'CloudWatchMetricCache' -Value $null
        }
        $_cache = [ref]$global:CloudWatchMetricCache

        if ($_refresh_cache -or -not $_cache.Value) {
            Write-Message -Progress $_cmdlet_name 'Downloading metrics.'
            $_cache.Value = Get-CWMetricList -Verbose:$false
        }
    }
    catch {
        # Remove caught exception emitted into $Error list.
        Pop-ErrorRecord $_

        # Re-throw caught exception.
        $PSCmdlet.ThrowTerminatingError($_)
    }

    # If there are no metrics to show, exit early.
    if (-not $_cache.Value) { return }

    #
}