function Show-AcmCertificate
{
    [CmdletBinding()]
    [Alias('cert_show')]
    param (
        [Parameter(Position = 0)]
        [ValidateSet('Association', 'Expiry', 'General', 'Validation')]
        [string]
        $View = 'General',

        [ValidateSet('InUse', 'Exportable', 'Renewable', 'Type', 'Status', $null)]
        [string]
        $GroupBy = 'Type',

        [Int[]]
        $Sort,

        [Int[]]
        $Exclude,
        
        [ScriptBlock]
        $Where = {$true},

        [switch]
        $PlainText,

        [switch]
        $NoRowSeparator
    )

    # Use snake_case.
    $_view             = $View
    $_group_by         = $GroupBy
    $_sort             = $Sort
    $_exclude          = $Exclude
    $_where            = $Where
    $_plain_text       = $PlainText.IsPresent
    $_no_row_separator = $NoRowSeparator.IsPresent

    # For easy pick-up later.
    $_cmdlet_name = $PSCmdlet.MyInvocation.MyCommand.Name
    $_dash        = $_plain_text ? '-' : "$($PSStyle.Dim)-$($PSStyle.Reset)"
    $_now         = Get-Date

    $_view_definition = @{
        Association = @(
            'CertificateId', 'CommonName', 'Type', 'AssociatedResource'
        )
        Expiry = @(
            'CertificateId', 'CommonName', 'Type', 'Renewable', 
            'IssuedAt', 'ImportedAt', 'NotBefore', 'NotAfter', 'DaysToExpiry'
        )
        General = @(
            'CertificateId', 'CommonName', 'SubjectAlternativeNames', 
            'Type', 'InUse', 'Renewable', 'Exportable', 'Status', 'ExpiryDate'
        )
        Validation = @(
            'CertificateId', 'CommonName', 'Type', 'Method', 'Challenge', 'Status'
        )
    }

    $_select_definition = @{
        AssociatedResource = {
            $_cert_detail_lookup[$_.CertificateArn].InUseBy ?? $_dash
        }
        CertificateId = {
            $_.CertificateArn -split '/' | Select-Object -Last 1
        }
        Challenge = {

        }
        CommonName = {
            $_cert_detail = $_cert_detail_lookup[$_.CertificateArn]
            $_cn          = ($_cert_detail.Subject -split ',') | Where-Object {$_ -like 'CN=*'}
            $_cn_value    = $_cn -split '=' | Select-Object -Last 1 
            $_cn_value
        }
        DaysToExpiry = {
            $_days = ($_.NotAfter - $_now).Days
            New-NumberInfo $_days
        }
        ExpiryDate = {
            $_.NotAfter ?? $_dash
        }
        Exportable = {
            $_desc = $_.ExportOption
            New-Checkbox -PlainText:$_plain_text -Description $_desc ($_desc -eq 'ENABLED')
        }
        ImportedAt = {
            $_.ImportedAt ?? $_dash
        }
        InUse = {
            $_desc = $_.InUse ? 'Yes' : 'No'
            New-Checkbox -PlainText:$_plain_text -Description $_desc $_.InUse
        }
        IssuedAt = {
            $_.IssuedAt ?? $_dash
        }
        Method = {

        }
        NotAfter = {
            $_.NotAfter ?? $_dash
        }
        NotBefore = {
            $_.NotBefore ?? $_dash
        }
        RequestedAt = {
            $_.RequestedAt ?? $_dash
        }
        Renewable = {
            $_desc = $_.RenewalEligibility
            New-Checkbox -PlainText:$_plain_text -Description $_desc ($_desc -eq 'ELIGIBLE')
        }
        Status = {
            $_status = $_.Status
            New-Checkbox -PlainText:$_plain_text -Description $_status ($_status -eq 'ISSUED')
        }
        SubjectAlternativeNames = {
            $_.SubjectAlternativeNameSummaries
        }
        Type = {
            $_.Type
        }
    }

    try {
        # Fetch certificates.
        Write-Message -Progress $_cmdlet_name 'Fetching Certificate.'
        $_cert_list = Get-ACMCertificateList -Verbose:$false

        # If there are no certificates to show, exit early.
        if (-not $_cert_list) { return }

        # Fetch certificates details.
        Write-Message -Progress $_cmdlet_name 'Fetching Certificate details.'
        $_cert_detail_lookup = `
            $_cert_list | Get-ACMCertificateDetail -Verbose:$false | Group-Object -AsHashTable CertificateArn 
        
    }
    catch {
        # Remove caught exception emitted into $Error list.
        Pop-ErrorRecord $_

        # Re-throw caught exception.
        $PSCmdlet.ThrowTerminatingError($_)  
    }

    # Apply default sort order.
    if ($_group_by -eq 'Type' -and
        -not $PSBoundParameters.Keys.Contains('Exclude') -and
        -not $PSBoundParameters.Keys.Contains('Sort')
    ) {
        $_sort = @(2) # => Sort by CommonName
    }

    # Manufacture the select list, sort list and project list.
    $_select_list, $_sort_list, $_project_list = Get-QueryDefinition `
        -SelectDefinition $_select_definition `
        -ViewDefinition   $_view_definition `
        -View             $_view `
        -GroupBy          $_group_by `
        -Sort             $_sort `
        -Exclude          $_exclude

    # Generate output after sorting and exclusion.
    $_output = $_cert_list `
        | Select-Object $_select_list | Sort-Object $_sort_list | Select-Object $_project_list | Where-Object $_where

    # Print out the output. If -PassThru, put the objects in the pipeline.
    if ($_pass_thru) {
        $_output
    } else {
        if ($global:EnableHtmlOutput) {
            $_output | Format-Html -GroupBy $_group_by | Remove-PSStyle
        } else {
            $_align_left  = @('InUse', 'Renewable', 'Exportable')
            $_align_right = @('RequestedAt', 'IssuedAt', 'ImportedAt', 'NotBefore', 'NotAfter')
            $_output | Format-Column `
                -AlignLeft $_align_left `
                -AlignRight $_align_right `
                -GroupBy $_group_by `
                -PlainText:$_plain_text `
                -NoRowSeparator:$_no_row_separator
        }
    }
}
